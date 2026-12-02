import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

@MainActor
struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var key = ""
    @State private var includeKey = true
    @State private var shareItem: ShareItem?
    @State private var showPicker = false
    @State private var pickFolder = false
    @State private var linkText = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.apiKey.isEmpty ? "AIza…" : "Đã lưu — nhập key mới để thay", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    Button("Lưu API key") {
                        store.setAPIKey(key)
                        key = ""
                        message = "Đã lưu API key"
                    }
                    .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Label("YouTube Data API key", systemImage: "key.fill")
                } footer: {
                    Text("Bắt buộc để lấy số liệu kênh (miễn phí). Vào console.cloud.google.com → tạo project → bật “YouTube Data API v3” → Credentials → Create credentials → API key, rồi dán vào đây.")
                }

                Section {
                    Toggle("Tự động cập nhật khi mở app",
                           isOn: Binding(get: { store.autoRefreshEnabled },
                                         set: { store.autoRefreshEnabled = $0 }))
                } header: {
                    Label("Cập nhật số liệu", systemImage: "arrow.clockwise")
                }

                Section {
                    Toggle("Kèm API key trong file xuất", isOn: $includeKey)
                    Button("Xuất Excel (.csv)") { export(csv: true) }
                    Button("Sao lưu dữ liệu (.json)") { export(csv: false) }
                } header: {
                    Label("Xuất / sao lưu", systemImage: "square.and.arrow.up")
                } footer: {
                    Text("Sau khi xuất, chọn “Lưu vào Tệp” hoặc Google Drive trong bảng chia sẻ. File có kèm key thì hãy giữ kín.")
                }

                Section {
                    if let name = store.syncFolderName {
                        LabeledContent("Thư mục", value: name)
                        if !store.syncStatus.isEmpty {
                            Text(store.syncStatus).font(.footnote).foregroundColor(.secondary)
                        }
                        Button("Đồng bộ ngay") { syncNow() }
                        Button("Đổi thư mục…") { pickFolder = true; showPicker = true }
                        Button("Tắt đồng bộ", role: .destructive) { store.disconnectSyncFolder() }
                    } else {
                        Button("Chọn thư mục Google Drive / iCloud…") { pickFolder = true; showPicker = true }
                    }
                } header: {
                    Label("Đồng bộ dữ liệu (Google Drive)", systemImage: "arrow.triangle.2.circlepath")
                } footer: {
                    Text("Cài app Google Drive trên iPhone, bấm nút trên rồi chọn thư mục trong “Drive của tôi” (vd: YTManager — trùng thư mục bạn chọn bên Windows). App tự lưu bản sao (kênh + API key) vào đó sau mỗi thay đổi và tự lấy dữ liệu mới khi mở app. Chỉ gộp thêm kênh còn thiếu, không ghi đè kênh đang có.")
                }

                Section {
                    TextField("Dán link file .json trên Google Drive", text: $linkText, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.URL)
                        .lineLimit(1...3)
                    Button {
                        importLink()
                    } label: {
                        HStack {
                            Text("Nhập từ link")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy || linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Chọn file .json từ Tệp / Drive…") { pickFolder = false; showPicker = true }
                    Button("Dán nội dung JSON từ bộ nhớ tạm") { importClipboard() }
                } header: {
                    Label("Nhập dữ liệu từ file sao lưu (.json)", systemImage: "square.and.arrow.down")
                } footer: {
                    Text("Link Drive: mở file .json trong Drive → Chia sẻ → “Bất kỳ ai có đường liên kết” → Sao chép liên kết rồi dán vào ô trên. Hoặc dùng “Chọn file” để mở trực tiếp từ app Drive/Tệp. Dùng chung định dạng với bản Windows.")
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }.bold()
                }
            }
            .sheet(item: $shareItem) { item in ShareSheet(url: item.url) }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: pickFolder ? [.folder] : [.json, .plainText, .data]) { result in
                if pickFolder { handleFolder(result) } else { handleImport(result) }
            }
            .alert("Thông báo",
                   isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
        }
    }

    private func export(csv: Bool) {
        do {
            let url = try (csv ? store.exportCSV(includeKey: includeKey) : store.exportJSON(includeKey: includeKey))
            shareItem = ShareItem(url: url)
        } catch {
            message = "Không xuất được file: \(error.localizedDescription)"
        }
    }

    private func handleFolder(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            do {
                let n = try store.connectSyncFolder(url)
                message = "Đã bật đồng bộ với thư mục “\(url.lastPathComponent)”. Lấy về \(n) kênh mới."
            } catch {
                message = "Không bật được đồng bộ: \(error.localizedDescription)"
            }
        case .failure(let e):
            message = e.localizedDescription
        }
    }

    private func syncNow() {
        do {
            let n = try store.syncNow()
            message = "Đã đồng bộ. Lấy về \(n) kênh mới."
        } catch {
            message = error.localizedDescription
        }
    }

    private func importLink() {
        busy = true
        Task {
            do {
                let n = try await store.importFromLink(linkText)
                message = "Đã nhập \(n) kênh mới từ link"
                linkText = ""
            } catch {
                message = error.localizedDescription
            }
            busy = false
        }
    }

    private func importClipboard() {
        guard let text = UIPasteboard.general.string, let raw = text.data(using: .utf8) else {
            message = "Bộ nhớ tạm đang trống — hãy sao chép nội dung file .json trước."
            return
        }
        do {
            let n = try store.importJSON(raw)
            message = "Đã nhập \(n) kênh mới"
        } catch {
            message = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                let n = try store.importJSON(raw)
                message = "Đã nhập \(n) kênh mới" + (store.apiKey.isEmpty ? "" : " (API key đã có)")
            } catch {
                message = error.localizedDescription
            }
        case .failure(let e):
            message = e.localizedDescription
        }
    }
}
