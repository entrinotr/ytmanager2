import SwiftUI
import UIKit

// MARK: - Chi tiết kênh

@MainActor
struct ChannelDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let channelID: String

    @State private var email = ""
    @State private var monetized = "no"
    @State private var note = ""
    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var busy = false
    @State private var toastMsg: String?

    var body: some View {
        Group {
            if let c = store.channel(channelID) {
                content(c)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "trash.slash").font(.largeTitle).foregroundColor(.secondary)
                    Text("Kênh đã bị xoá").foregroundColor(.secondary)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func dirty(_ c: Channel) -> Bool {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != c.email
            || monetized != c.monetized
            || note.trimmingCharacters(in: .whitespacesAndNewlines) != c.note
    }

    private func content(_ c: Channel) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                header(c)

                HStack(spacing: 10) {
                    StatTile(icon: "person.2.fill", value: Fmt.subs(c), label: "Đăng ký")
                    StatTile(icon: "eye.fill", value: Fmt.short(c.views), label: "Lượt xem")
                    StatTile(icon: "play.rectangle.fill", value: Fmt.num(c.videos), label: "Video")
                }

                manageCard(c)
                actionsCard(c)
                infoCard(c)

                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Xoá kênh khỏi danh sách", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .background(Color.red.opacity(0.1))
                .foregroundColor(.red)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(c.title)
        .toast($toastMsg)
        .onAppear {
            if !loaded {
                email = c.email
                monetized = c.monetized
                note = c.note
                loaded = true
            }
        }
        .confirmationDialog("Xoá kênh “\(c.title)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Xoá", role: .destructive) {
                store.delete(id: c.id)
                dismiss()
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Chỉ xoá trong app, không ảnh hưởng kênh trên YouTube.")
        }
    }

    private func header(_ c: Channel) -> some View {
        VStack(spacing: 10) {
            Avatar(channel: c, size: 88)
                .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 3))
            Text(c.title)
                .font(.title3.bold())
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            if !c.handle.isEmpty {
                Text("@" + c.handle).font(.subheadline).foregroundColor(.white.opacity(0.7))
            }
            MonetBadge(value: c.monetized, compact: false)
                .padding(4)
                .background(Color.white.opacity(0.92))
                .clipShape(Capsule())
            if !c.lastError.isEmpty {
                Text("Lần cập nhật gần nhất bị lỗi: \(c.lastError)")
                    .font(.caption)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(10)
                    .background(Color.red.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Theme.headerGradient)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func manageCard(_ c: Channel) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Quản lý", systemImage: "slider.horizontal.3").font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                Text("Mail quản lý kênh").font(.caption).foregroundColor(.secondary)
                MailPicker(email: $email)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Đã bật kiếm tiền chưa?").font(.caption).foregroundColor(.secondary)
                Picker("Kiếm tiền", selection: $monetized) {
                    Text("Chưa bật").tag("no")
                    Text("Chờ duyệt").tag("pending")
                    Text("Đã bật").tag("yes")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Ghi chú").font(.caption).foregroundColor(.secondary)
                TextField("Ghi chú riêng của bạn…", text: $note, axis: .vertical)
                    .lineLimit(2...6)
                    .fieldBox()
            }

            Button { save(c) } label: {
                Label("Lưu thay đổi", systemImage: "checkmark")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!dirty(c))
            .opacity(dirty(c) ? 1 : 0.45)
        }
        .card()
    }

    private func actionsCard(_ c: Channel) -> some View {
        HStack(spacing: 10) {
            ActionTile(icon: "arrow.clockwise", title: busy ? "Đang cập nhật…" : "Cập nhật") {
                Task {
                    busy = true
                    await store.refresh(id: c.id)
                    busy = false
                    toastMsg = "Đã cập nhật số liệu"
                }
            }
            .disabled(busy)

            ActionTile(icon: "safari", title: "Mở kênh") {
                if let u = URL(string: c.url) { openURL(u) }
            }

            ActionTile(icon: "play.rectangle", title: "YouTube Studio") {
                if let u = URL(string: "https://studio.youtube.com/channel/\(c.channelId)") { openURL(u) }
            }
        }
    }

    private func infoCard(_ c: Channel) -> some View {
        VStack(spacing: 0) {
            InfoRow(label: "Tổng lượt xem", value: Fmt.num(c.views))
            InfoRow(label: "Quốc gia", value: c.country.isEmpty ? "—" : c.country)
            InfoRow(label: "Ngày tạo kênh", value: Fmt.date(c.publishedAt))
            InfoRow(label: "Thêm vào app", value: Fmt.date(c.addedAt))
            InfoRow(label: "Cập nhật số liệu", value: Fmt.date(c.updatedAt))
            InfoRow(label: "ID kênh", value: c.channelId, last: true)
        }
        .card()
    }

    private func save(_ c: Channel) {
        if let err = store.update(id: c.id, email: email, monetized: monetized, note: note) {
            toastMsg = err
        } else {
            toastMsg = "Đã lưu thay đổi"
            // đồng bộ lại ô nhập (đã chuẩn hoá chữ thường / bỏ khoảng trắng)
            email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

struct ActionTile: View {
    let icon: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Theme.card)
            .foregroundColor(Theme.navy)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var last = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Text(label).font(.subheadline).foregroundColor(.secondary)
                Spacer(minLength: 12)
                Text(value)
                    .font(.subheadline)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 10)
            if !last { Divider() }
        }
    }
}

// MARK: - Thêm kênh

@MainActor
struct AddChannelView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var email: String
    @State private var links = ""
    @State private var monetized = "no"
    @State private var note = ""
    @State private var busy = false
    @State private var results: [AddResult] = []

    init(initialEmail: String) {
        _email = State(initialValue: initialEmail)
    }

    private var hasLinks: Bool {
        !links.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if store.apiKey.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.orange)
                            Text("Chưa có API key. Hãy đóng cửa sổ này, vào ⚙ Cài đặt và nhập YouTube API key trước khi thêm kênh.")
                                .font(.footnote)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.orange.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    // 1. Link
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("1. Link kênh", systemImage: "link").font(.headline)
                            Spacer()
                            Button {
                                if let t = UIPasteboard.general.string, !t.isEmpty {
                                    links = links.isEmpty ? t : links + "\n" + t
                                }
                            } label: {
                                Label("Dán", systemImage: "doc.on.clipboard").font(.subheadline.weight(.semibold))
                            }
                        }
                        TextEditor(text: $links)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 110)
                            .padding(8)
                            .background(Theme.field)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        Text("Mỗi dòng một link. Nhận @tên-kênh, youtube.com/channel/UC…, /c/…, link video…")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .card()

                    // 2. Mail
                    VStack(alignment: .leading, spacing: 10) {
                        Label("2. Mail quản lý kênh", systemImage: "envelope.fill").font(.headline)
                        MailPicker(email: $email)
                        Text("Các kênh cùng mail sẽ tự gom vào một nhóm.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .card()

                    // 3. Kiếm tiền + ghi chú
                    VStack(alignment: .leading, spacing: 12) {
                        Label("3. Thông tin thêm", systemImage: "slider.horizontal.3").font(.headline)
                        Text("Đã bật kiếm tiền chưa?").font(.caption).foregroundColor(.secondary)
                        Picker("Kiếm tiền", selection: $monetized) {
                            Text("Chưa bật").tag("no")
                            Text("Chờ duyệt").tag("pending")
                            Text("Đã bật").tag("yes")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        TextField("Ghi chú (tuỳ chọn)", text: $note)
                            .fieldBox()
                    }
                    .card()

                    if !results.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Kết quả").font(.headline)
                            ForEach(results) { r in
                                if let e = r.error {
                                    Label(r.input.isEmpty ? e : "\(r.input) — \(e)", systemImage: "xmark.circle.fill")
                                        .font(.footnote)
                                        .foregroundColor(.red)
                                } else {
                                    Label(r.title, systemImage: "checkmark.circle.fill")
                                        .font(.footnote)
                                        .foregroundColor(Theme.green)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
                .padding(16)
                .padding(.bottom, 80)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Thêm kênh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { add() } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) }
                        Text(busy ? "Đang lấy thông tin…" : "Thêm kênh")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(busy || !hasLinks)
                .opacity(busy || !hasLinks ? 0.5 : 1)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial)
            }
        }
    }

    private func add() {
        busy = true
        Task {
            let res = await store.addChannels(links: links, email: email, monetized: monetized, note: note)
            results = res
            busy = false
            let failed = res.filter { $0.error != nil }
            if failed.isEmpty {
                dismiss()
            } else {
                // Giữ lại các link lỗi để sửa và thử lại
                let bad = failed.map { $0.input }.filter { !$0.isEmpty }
                if !bad.isEmpty { links = bad.joined(separator: "\n") }
            }
        }
    }
}
