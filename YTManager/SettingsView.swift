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
    @State private var importing = false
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
                    Text("YouTube Data API key")
                } footer: {
                    Text("Bắt buộc để lấy số liệu kênh (miễn phí). Vào console.cloud.google.com → tạo project → bật “YouTube Data API v3” → Credentials → Create credentials → API key, rồi dán vào đây.")
                }

                Section("Cập nhật") {
                    Toggle("Tự động cập nhật khi mở app",
                           isOn: Binding(get: { store.autoRefreshEnabled },
                                         set: { store.autoRefreshEnabled = $0 }))
                }

                Section {
                    Toggle("Kèm API key trong file xuất", isOn: $includeKey)
                    Button("Xuất Excel (.csv)") { export(csv: true) }
                    Button("Sao lưu dữ liệu (.json)") { export(csv: false) }
                } header: {
                    Text("Xuất / sao lưu")
                } footer: {
                    Text("Sau khi xuất, chọn “Lưu vào Tệp” hoặc Google Drive trong bảng chia sẻ. File có kèm key thì hãy giữ kín.")
                }

                Section {
                    Button("Chọn file sao lưu (.json)…") { importing = true }
                } header: {
                    Text("Nhập dữ liệu")
                } footer: {
                    Text("Chọn file từ Tệp, iCloud Drive hoặc Google Drive. Dùng chung định dạng với bản Windows. Chỉ thêm các kênh còn thiếu, không ghi đè kênh đang có.")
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
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                handleImport(result)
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
