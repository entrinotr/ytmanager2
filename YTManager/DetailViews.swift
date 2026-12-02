import SwiftUI

// MARK: - Chi tiết kênh

@MainActor
struct ChannelDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let channelID: String

    @State private var email = ""
    @State private var monetized = "no"
    @State private var note = ""
    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var busy = false
    @State private var info: String?

    var body: some View {
        Group {
            if let c = store.channel(channelID) {
                content(c)
            } else {
                Text("Kênh đã bị xoá").foregroundColor(.secondary)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .alert("Thông báo",
               isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(info ?? "")
        }
    }

    private func content(_ c: Channel) -> some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Avatar(channel: c, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.title).font(.headline)
                        MonetBadge(value: c.monetized)
                    }
                }
                if !c.lastError.isEmpty {
                    Text("⚠︎ Lần cập nhật gần nhất bị lỗi: \(c.lastError)")
                        .font(.footnote)
                        .foregroundColor(.red)
                }
            }

            Section("Số liệu") {
                LabeledContent("Người đăng ký", value: Fmt.subs(c))
                LabeledContent("Tổng lượt xem", value: Fmt.num(c.views))
                LabeledContent("Tổng video", value: Fmt.num(c.videos))
                LabeledContent("Quốc gia", value: c.country.isEmpty ? "—" : c.country)
                LabeledContent("Ngày tạo kênh", value: Fmt.date(c.publishedAt))
            }

            Section("Quản lý") {
                HStack {
                    TextField("Mail quản lý kênh", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    if !store.mails.isEmpty {
                        Menu {
                            ForEach(store.mails, id: \.self) { m in
                                Button(m) { email = m }
                            }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                        }
                    }
                }
                Picker("Đã bật kiếm tiền?", selection: $monetized) {
                    Text("Chưa bật").tag("no")
                    Text("Đang chờ duyệt").tag("pending")
                    Text("Đã bật").tag("yes")
                }
                TextField("Ghi chú", text: $note, axis: .vertical)
                    .lineLimit(2...6)
                Button("Lưu thay đổi") { save(c) }
            }

            Section {
                Button {
                    Task {
                        busy = true
                        await store.refresh(id: c.id)
                        busy = false
                    }
                } label: {
                    HStack {
                        Text("Cập nhật số liệu")
                        if busy { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy)

                if let u = URL(string: c.url), !c.url.isEmpty {
                    Link("Mở kênh trên YouTube", destination: u)
                }
                if !c.channelId.isEmpty, let s = URL(string: "https://studio.youtube.com/channel/\(c.channelId)") {
                    Link("Mở YouTube Studio", destination: s)
                }
            }

            Section {
                Button("Xoá kênh khỏi danh sách", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Chỉ xoá trong app, không ảnh hưởng kênh trên YouTube.")
            }

            Section("Thông tin thêm") {
                LabeledContent("Thêm vào app", value: Fmt.date(c.addedAt))
                LabeledContent("Cập nhật số liệu", value: Fmt.date(c.updatedAt))
                LabeledContent("ID kênh", value: c.channelId)
            }
        }
        .navigationTitle(c.title)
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
        }
    }

    private func save(_ c: Channel) {
        if let err = store.update(id: c.id, email: email, monetized: monetized, note: note) {
            info = err
        } else {
            info = "Đã lưu"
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

    var body: some View {
        NavigationStack {
            Form {
                if store.apiKey.isEmpty {
                    Section {
                        Text("Chưa có API key. Hãy nhập key trong ⚙ Cài đặt trước khi thêm kênh.")
                            .font(.footnote)
                            .foregroundColor(.orange)
                    }
                }

                Section {
                    TextEditor(text: $links)
                        .frame(minHeight: 110)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                } header: {
                    Text("Link kênh (mỗi dòng một link)")
                } footer: {
                    Text("Nhận link @tên-kênh, /channel/UC…, /c/…, /user/…, link video, hoặc chỉ cần gõ @tên-kênh.")
                }

                Section {
                    HStack {
                        TextField("vd: mailA@gmail.com", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        if !store.mails.isEmpty {
                            Menu {
                                ForEach(store.mails, id: \.self) { m in
                                    Button(m) { email = m }
                                }
                            } label: {
                                Image(systemName: "chevron.up.chevron.down")
                            }
                        }
                    }
                } header: {
                    Text("Mail quản lý kênh")
                } footer: {
                    Text("Các kênh cùng mail sẽ tự gom vào một nhóm.")
                }

                Section {
                    Picker("Đã bật kiếm tiền?", selection: $monetized) {
                        Text("Chưa bật").tag("no")
                        Text("Đang chờ duyệt").tag("pending")
                        Text("Đã bật").tag("yes")
                    }
                    TextField("Ghi chú (tuỳ chọn)", text: $note)
                }

                if !results.isEmpty {
                    Section("Kết quả") {
                        ForEach(results) { r in
                            if let e = r.error {
                                Text("✗ \(r.input.isEmpty ? "" : r.input + " — ")\(e)")
                                    .font(.footnote)
                                    .foregroundColor(.red)
                            } else {
                                Text("✓ \(r.title)").font(.footnote).foregroundColor(.green)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Thêm kênh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if busy {
                        ProgressView()
                    } else {
                        Button("Thêm") { add() }.bold()
                    }
                }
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
