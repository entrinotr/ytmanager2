import Foundation

/// Một kênh YouTube. Tên trường (JSON) trùng với bản Windows nên file sao lưu dùng chung được 2 chiều.
struct Channel: Codable, Identifiable, Equatable {
    var id: String
    var channelId: String
    var url: String
    var handle: String
    var title: String
    var thumb: String
    var descriptionText: String
    var country: String
    var publishedAt: String
    var subscribers: Int64
    var views: Int64
    var videos: Int64
    var hiddenSubs: Bool
    var approx: Bool
    var email: String
    var monetized: String      // "yes" | "no" | "pending"
    var note: String
    var addedAt: String
    var updatedAt: String
    var lastError: String

    enum CodingKeys: String, CodingKey {
        case id, channelId, url, handle, title, thumb
        case descriptionText = "description"
        case country, publishedAt, subscribers, views, videos, hiddenSubs, approx
        case email, monetized, note, addedAt, updatedAt, lastError
    }

    init(id: String = UUID().uuidString,
         channelId: String = "",
         url: String = "",
         handle: String = "",
         title: String = "",
         thumb: String = "",
         descriptionText: String = "",
         country: String = "",
         publishedAt: String = "",
         subscribers: Int64 = -1,
         views: Int64 = -1,
         videos: Int64 = -1,
         hiddenSubs: Bool = false,
         approx: Bool = false,
         email: String = "",
         monetized: String = "no",
         note: String = "",
         addedAt: String = "",
         updatedAt: String = "",
         lastError: String = "") {
        self.id = id
        self.channelId = channelId
        self.url = url
        self.handle = handle
        self.title = title
        self.thumb = thumb
        self.descriptionText = descriptionText
        self.country = country
        self.publishedAt = publishedAt
        self.subscribers = subscribers
        self.views = views
        self.videos = videos
        self.hiddenSubs = hiddenSubs
        self.approx = approx
        self.email = email
        self.monetized = monetized
        self.note = note
        self.addedAt = addedAt
        self.updatedAt = updatedAt
        self.lastError = lastError
    }

    // Đọc "dễ tính": thiếu trường nào cũng không lỗi (file từ bản Windows hoặc bản cũ).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? "" }
        func n(_ k: CodingKeys) -> Int64 { (try? c.decodeIfPresent(Int64.self, forKey: k)) ?? -1 }
        func b(_ k: CodingKeys) -> Bool { (try? c.decodeIfPresent(Bool.self, forKey: k)) ?? false }
        let rawId = s(.id)
        self.init(
            id: rawId.isEmpty ? UUID().uuidString : rawId,
            channelId: s(.channelId), url: s(.url), handle: s(.handle), title: s(.title),
            thumb: s(.thumb), descriptionText: s(.descriptionText), country: s(.country),
            publishedAt: s(.publishedAt),
            subscribers: n(.subscribers), views: n(.views), videos: n(.videos),
            hiddenSubs: b(.hiddenSubs), approx: b(.approx),
            email: s(.email).lowercased(),
            monetized: ["yes", "no", "pending"].contains(s(.monetized)) ? s(.monetized) : "no",
            note: s(.note), addedAt: s(.addedAt), updatedAt: s(.updatedAt), lastError: s(.lastError))
    }
}

struct AppData: Codable {
    var apiKey: String = ""
    var channels: [Channel] = []

    enum CodingKeys: String, CodingKey { case apiKey, channels }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        apiKey = (try? c.decodeIfPresent(String.self, forKey: .apiKey)) ?? ""
        channels = (try? c.decodeIfPresent([Channel].self, forKey: .channels)) ?? []
    }
}

/// Nhóm kênh theo mail quản lý.
struct MailGroup: Identifiable {
    let email: String          // "" = chưa gán mail
    let channels: [Channel]
    var id: String { email }
    var title: String { email.isEmpty ? "Chưa gán mail" : email }
    var monetizedCount: Int { channels.filter { $0.monetized == "yes" }.count }
}

struct AddResult: Identifiable {
    let id = UUID()
    let input: String
    let error: String?        // nil = thành công
    let title: String
}

enum Fmt {
    private static let nf: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "vi_VN")
        return f
    }()


    private static let compact: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "vi_VN")
        f.maximumFractionDigits = 1
        f.minimumFractionDigits = 0
        return f
    }()

    /// Số rút gọn cho thẻ nhỏ: 1,2K · 3,4 tr · 1,1 tỷ
    static func short(_ n: Int64) -> String {
        if n < 0 { return "—" }
        let d = Double(n)
        var v = d
        var suffix = ""
        if d >= 1e9 { v = d / 1e9; suffix = " tỷ" }
        else if d >= 1e6 { v = d / 1e6; suffix = " tr" }
        else if d >= 1e3 { v = d / 1e3; suffix = "K" }
        else { return String(n) }
        return (compact.string(from: NSNumber(value: v)) ?? String(v)) + suffix
    }

    static func shortSubs(_ c: Channel) -> String {
        if c.hiddenSubs { return "Ẩn" }
        return (c.approx ? "~" : "") + short(c.subscribers)
    }

    static func num(_ n: Int64) -> String {
        n < 0 ? "—" : (nf.string(from: NSNumber(value: n)) ?? String(n))
    }

    static func subs(_ c: Channel) -> String {
        if c.hiddenSubs { return "Ẩn" }
        return (c.approx ? "~" : "") + num(c.subscribers)
    }

    static func monetizedLabel(_ m: String) -> String {
        switch m {
        case "yes": return "Đã bật kiếm tiền"
        case "pending": return "Chờ duyệt"
        default: return "Chưa bật"
        }
    }

    static func monetizedShort(_ m: String) -> String {
        switch m {
        case "yes": return "Đã bật"
        case "pending": return "Chờ duyệt"
        default: return "Chưa bật"
        }
    }

    static func date(_ iso: String) -> String {
        guard !iso.isEmpty else { return "—" }
        let p = ISO8601DateFormatter()
        let p2 = ISO8601DateFormatter()
        p2.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let d = p.date(from: iso) ?? p2.date(from: iso) else { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: d)
    }
}
