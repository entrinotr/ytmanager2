import Foundation
import SwiftUI

/// Hằng số dùng chung (nằm ngoài Store để dùng được từ luồng nền)
enum SyncConst {
    static let file = "YTChannelManager-backup.json"   // cùng tên file với bản Windows
    static let bookmark = "syncBookmark"
    static let name = "syncFolderName"
}

@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var refreshing = false
    @Published var notice: String?

    private let fileURL: URL
    private var lastRefresh = Date.distantPast

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = dir.appendingPathComponent("ytmanager-data.json")
        load()
    }

    // MARK: - Lưu / đọc

    private func load() {
        guard let raw = try? Data(contentsOf: fileURL) else { return }
        if let d = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = d
        } else {
            // File hỏng: giữ lại bản sao, không làm mất dữ liệu
            let bak = fileURL.deletingLastPathComponent().appendingPathComponent("ytmanager-data.corrupt.json")
            try? raw.write(to: bak)
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let raw = try? enc.encode(data) {
            try? raw.write(to: fileURL, options: .atomic)
        }
        scheduleSyncPush()
    }

    // MARK: - Truy vấn

    var channels: [Channel] { data.channels }
    var apiKey: String { data.apiKey }

    var autoRefreshEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "autoRefresh") as? Bool ?? true }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "autoRefresh")
        }
    }

    var mails: [String] {
        Array(Set(data.channels.map { $0.email }.filter { !$0.isEmpty })).sorted()
    }

    func channel(_ id: String) -> Channel? {
        data.channels.first { $0.id == id }
    }

    private func matches(_ c: Channel, _ q: String) -> Bool {
        if q.isEmpty { return true }
        return [c.email, c.title, c.handle, c.note, c.url].contains { $0.lowercased().contains(q) }
    }

    func filtered(_ query: String) -> [Channel] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return data.channels.filter { matches($0, q) }
    }

    func groups(query: String) -> [MailGroup] {
        let dict = Dictionary(grouping: filtered(query), by: { $0.email })
        let list = dict.map { MailGroup(email: $0.key, channels: $0.value) }
        return list.sorted { a, b in
            if a.email.isEmpty != b.email.isEmpty { return !a.email.isEmpty }
            return a.email < b.email
        }
    }

    // MARK: - Cài đặt

    func setAPIKey(_ k: String) {
        data.apiKey = k.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    // MARK: - Cập nhật dữ liệu kênh

    private func apply(_ info: ChannelInfo, to c: inout Channel) {
        c.channelId = info.channelId
        c.title = info.title
        if !info.thumb.isEmpty { c.thumb = info.thumb }
        c.descriptionText = info.description
        if !info.country.isEmpty { c.country = info.country }
        if !info.publishedAt.isEmpty { c.publishedAt = info.publishedAt }
        if !info.handle.isEmpty { c.handle = info.handle }
        if info.subscribers >= 0 || info.hiddenSubs { c.subscribers = info.subscribers }
        if info.views >= 0 { c.views = info.views }
        if info.videos >= 0 { c.videos = info.videos }
        c.hiddenSubs = info.hiddenSubs
        c.approx = false
        c.updatedAt = ISO8601DateFormatter().string(from: Date())
        c.lastError = ""
        c.url = c.handle.isEmpty
            ? "https://www.youtube.com/channel/\(c.channelId)"
            : "https://www.youtube.com/@\(c.handle)"
    }

    private func index(of id: String) -> Int? {
        data.channels.firstIndex { $0.id == id }
    }

    func addChannels(links: String, email: String, monetized: String, note: String) async -> [AddResult] {
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !mail.isEmpty && !mail.contains("@") {
            return [AddResult(input: "", error: "mail quản lý không hợp lệ (thiếu @)", title: "")]
        }
        let seps = CharacterSet(charactersIn: "\n\r,; \t")
        let inputs = links.components(separatedBy: seps).filter { !$0.isEmpty }
        if inputs.isEmpty {
            return [AddResult(input: "", error: "hãy dán ít nhất một link kênh", title: "")]
        }
        if inputs.count > 100 {
            return [AddResult(input: "", error: "mỗi lần thêm tối đa 100 link", title: "")]
        }

        var results: [AddResult] = []
        for input in inputs {
            do {
                let ref = try YouTubeAPI.parse(input)
                let info = try await YouTubeAPI.fetch(ref, key: data.apiKey)
                if let ex = data.channels.first(where: { $0.channelId == info.channelId }) {
                    let who = ex.email.isEmpty ? "chưa gán mail" : ex.email
                    results.append(AddResult(input: input, error: "kênh “\(ex.title)” đã có trong danh sách (\(who))", title: ""))
                    continue
                }
                var c = Channel()
                c.email = mail
                c.monetized = ["yes", "no", "pending"].contains(monetized) ? monetized : "no"
                c.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
                c.addedAt = ISO8601DateFormatter().string(from: Date())
                apply(info, to: &c)
                data.channels.append(c)
                save()
                results.append(AddResult(input: input, error: nil, title: c.title))
            } catch {
                results.append(AddResult(input: input, error: error.localizedDescription, title: ""))
            }
        }
        return results
    }

    func refreshAll(auto: Bool = false) async {
        guard !refreshing, !data.channels.isEmpty else { return }
        guard !data.apiKey.isEmpty else {
            if !auto { notice = "Chưa có API key — vào Cài đặt để nhập key." }
            return
        }
        refreshing = true
        defer { refreshing = false }

        let ids = data.channels.map { $0.channelId }
        var got: [String: ChannelInfo] = [:]
        var failure: String?
        do {
            got = try await YouTubeAPI.fetchBatch(ids: ids, key: data.apiKey)
        } catch {
            failure = error.localizedDescription
        }
        var errors = 0
        for i in data.channels.indices {
            let cid = data.channels[i].channelId
            if let info = got[cid] {
                apply(info, to: &data.channels[i])
            } else {
                data.channels[i].lastError = failure ?? "không tìm thấy kênh (có thể đã bị xoá/khoá)"
                errors += 1
            }
        }
        save()
        lastRefresh = Date()
        if errors > 0 {
            notice = "Cập nhật xong — \(errors) kênh bị lỗi" + (failure.map { ": \($0)" } ?? "")
        } else if !auto {
            notice = "Đã cập nhật số liệu tất cả kênh"
        }
    }

    func refresh(id: String) async {
        guard let i = index(of: id) else { return }
        let cid = data.channels[i].channelId
        do {
            let info = try await YouTubeAPI.fetch(ChannelRef(id: cid), key: data.apiKey)
            if let j = index(of: id) { apply(info, to: &data.channels[j]) }
        } catch {
            if let j = index(of: id) { data.channels[j].lastError = error.localizedDescription }
            notice = error.localizedDescription
        }
        save()
    }

    /// Tự cập nhật khi mở app (hoặc quay lại app sau > 30 phút).
    func autoRefreshIfNeeded(force: Bool = false) async {
        guard autoRefreshEnabled else { return }
        if !force && Date().timeIntervalSince(lastRefresh) < 30 * 60 { return }
        await refreshAll(auto: true)
    }

    // MARK: - Sửa / xoá

    func update(id: String, email: String, monetized: String, note: String) -> String? {
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !mail.isEmpty && !mail.contains("@") { return "Mail quản lý không hợp lệ (thiếu @)" }
        guard let i = index(of: id) else { return "Không tìm thấy kênh" }
        data.channels[i].email = mail
        data.channels[i].monetized = ["yes", "no", "pending"].contains(monetized) ? monetized : "no"
        data.channels[i].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
        return nil
    }

    func delete(id: String) {
        data.channels.removeAll { $0.id == id }
        save()
    }

    // MARK: - Nhập / xuất

    /// Gộp dữ liệu từ file sao lưu (JSON, dùng chung với bản Windows). Trả về số kênh mới.
    func importJSON(_ raw: Data) throws -> Int {
        let d: AppData
        do {
            d = try JSONDecoder().decode(AppData.self, from: raw)
        } catch {
            throw YTError("file sao lưu không hợp lệ")
        }
        var have = Set(data.channels.map { $0.channelId })
        var added = 0
        for var c in d.channels where !c.channelId.isEmpty && !have.contains(c.channelId) {
            c.id = UUID().uuidString
            if c.addedAt.isEmpty { c.addedAt = ISO8601DateFormatter().string(from: Date()) }
            data.channels.append(c)
            have.insert(c.channelId)
            added += 1
        }
        if data.apiKey.isEmpty, !d.apiKey.isEmpty { data.apiKey = d.apiKey }
        save()
        return added
    }

    private func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    func exportJSON(includeKey: Bool) throws -> URL {
        var out = data
        if !includeKey { out.apiKey = "" }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let raw = try enc.encode(out)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ytmanager-backup-\(stamp()).json")
        try raw.write(to: url, options: .atomic)
        return url
    }

    /// CSV (UTF-8 có BOM) — mở được bằng Excel / Google Sheets.
    func exportCSV(includeKey: Bool) throws -> URL {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Mail quản lý,Tên kênh,Link,Người đăng ký,Tổng lượt xem,Tổng video,Bật kiếm tiền,Ghi chú,Cập nhật"]
        let sorted = data.channels.sorted { $0.email < $1.email }
        for c in sorted {
            let row: [String] = [
                q(c.email), q(c.title), q(c.url),
                c.subscribers < 0 ? "" : String(c.subscribers),
                c.views < 0 ? "" : String(c.views),
                c.videos < 0 ? "" : String(c.videos),
                q(Fmt.monetizedShort(c.monetized)), q(c.note), q(c.updatedAt)
            ]
            lines.append(row.joined(separator: ","))
        }
        if includeKey {
            lines.append("")
            lines.append("\(q("YouTube API key")),\(q(data.apiKey))")
        }
        let text = "\u{FEFF}" + lines.joined(separator: "\r\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ytmanager-kenh-\(stamp()).csv")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
    // MARK: - Đồng bộ thư mục (Google Drive / iCloud Drive / OneDrive… qua app Tệp)

    @Published var syncFolderName: String? = UserDefaults.standard.string(forKey: SyncConst.name)
    @Published var syncStatus = ""

    private func setSyncStatus(_ s: String) { syncStatus = s }

    nonisolated private static func withFolder<T>(_ bookmark: Data, _ body: (URL) throws -> T) throws -> T {
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        return try body(folder)
    }

    nonisolated static func writeBackup(bookmark: Data, data: AppData) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let raw = try enc.encode(data)
        try withFolder(bookmark) { (folder: URL) throws -> Void in
            let f = folder.appendingPathComponent(SyncConst.file)
            var coordErr: NSError?
            var writeErr: Error?
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: f, options: .forReplacing, error: &coordErr) { u in
                do { try raw.write(to: u) } catch { writeErr = error }
            }
            if let e = coordErr { throw e }
            if let e = writeErr { throw e }
        }
    }

    nonisolated static func readBackup(bookmark: Data) throws -> Data? {
        try withFolder(bookmark) { (folder: URL) throws -> Data? in
            let f = folder.appendingPathComponent(SyncConst.file)
            var coordErr: NSError?
            var result: Data?
            var readErr: Error?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: f, options: [], error: &coordErr) { u in
                if FileManager.default.fileExists(atPath: u.path) {
                    do { result = try Data(contentsOf: u) } catch { readErr = error }
                }
            }
            if let e = coordErr { throw e }
            if let e = readErr { throw e }
            return result
        }
    }

    private var syncBookmark: Data? { UserDefaults.standard.data(forKey: SyncConst.bookmark) }

    private func scheduleSyncPush() {
        guard let bm = syncBookmark else { return }
        let snapshot = data
        Task.detached { [weak self] in
            do {
                try Store.writeBackup(bookmark: bm, data: snapshot)
                let f = DateFormatter()
                f.dateFormat = "HH:mm dd/MM"
                await self?.setSyncStatus("✓ Đã đồng bộ lúc " + f.string(from: Date()))
            } catch {
                await self?.setSyncStatus("⚠︎ Lỗi ghi vào thư mục đồng bộ: \(error.localizedDescription)")
            }
        }
    }

    /// Chọn thư mục đồng bộ: gộp dữ liệu đang có trong thư mục (nếu có) rồi mới bật tự động ghi.
    func connectSyncFolder(_ url: URL) throws -> Int {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let bm = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        var added = 0
        if let raw = try Store.readBackup(bookmark: bm) {
            added = try importJSON(raw)          // chưa bật đồng bộ nên chưa ghi đè gì lên Drive
        }
        UserDefaults.standard.set(bm, forKey: SyncConst.bookmark)
        UserDefaults.standard.set(url.lastPathComponent, forKey: SyncConst.name)
        syncFolderName = url.lastPathComponent
        scheduleSyncPush()
        return added
    }

    func disconnectSyncFolder() {
        UserDefaults.standard.removeObject(forKey: SyncConst.bookmark)
        UserDefaults.standard.removeObject(forKey: SyncConst.name)
        syncFolderName = nil
        syncStatus = ""
    }

    /// Lấy dữ liệu từ thư mục đồng bộ (gộp) rồi ghi lại bản mới nhất.
    @discardableResult
    func syncNow() throws -> Int {
        guard let bm = syncBookmark else { throw YTError("Chưa chọn thư mục đồng bộ") }
        var added = 0
        if let raw = try Store.readBackup(bookmark: bm) { added = try importJSON(raw) }
        scheduleSyncPush()
        return added
    }

    func pullSyncIfConfigured() {
        guard syncBookmark != nil else { return }
        do { _ = try syncNow() } catch { syncStatus = "⚠︎ " + error.localizedDescription }
    }

    // MARK: - Nhập từ link Google Drive / văn bản

    /// Đổi link chia sẻ Google Drive thành link tải trực tiếp.
    static func directURL(_ text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.contains("drive.google.com") || t.contains("docs.google.com") {
            var id: String?
            if let r = t.range(of: "/d/") {
                id = String(t[r.upperBound...].prefix { $0 != "/" && $0 != "?" && $0 != "&" })
            } else if let comps = URLComponents(string: t), let v = comps.queryItems?.first(where: { $0.name == "id" })?.value {
                id = v
            }
            if let id = id, !id.isEmpty {
                return URL(string: "https://drive.google.com/uc?export=download&id=\(id)")
            }
        }
        return URL(string: t)
    }

    func importFromLink(_ text: String) async throws -> Int {
        guard let url = Store.directURL(text) else { throw YTError("Link không hợp lệ") }
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(from: url)
        } catch {
            throw YTError("Không tải được file: \(error.localizedDescription)")
        }
        let code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            throw YTError("Không tải được file (mã \(code)). Kiểm tra file Drive đã chia sẻ “Bất kỳ ai có đường liên kết”.")
        }
        guard (try? JSONSerialization.jsonObject(with: result.0)) != nil else {
            throw YTError("Link này không trả về file JSON — hãy chia sẻ file Drive ở chế độ “Bất kỳ ai có đường liên kết”.")
        }
        return try importJSON(result.0)
    }
}
