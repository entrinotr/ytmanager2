import SwiftUI

// MARK: - Màn hình chính: danh sách mail

@MainActor
struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var showAdd = false
    @State private var showSettings = false

    private var groups: [MailGroup] { store.groups(query: query) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    StatsView()
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                        .listRowBackground(Color.clear)
                }

                if store.channels.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Image(systemName: "play.rectangle.on.rectangle")
                                .font(.system(size: 40))
                                .foregroundColor(.secondary)
                            Text("Chưa có kênh nào").font(.headline)
                            Text("Bấm dấu + ở góc trên để thêm kênh bằng link YouTube.\nNhớ nhập API key trong ⚙ Cài đặt trước.")
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        Button("Nhập dữ liệu / Đồng bộ Google Drive") { showSettings = true }
                    }
                } else {
                    Section("Mail quản lý") {
                        NavigationLink {
                            ChannelListView(mail: nil, query: query)
                        } label: {
                            HStack {
                                Label("Tất cả kênh của tôi", systemImage: "tray.full")
                                Spacer()
                                Text("\(groups.reduce(0) { $0 + $1.channels.count })")
                                    .foregroundColor(.secondary)
                            }
                        }
                        ForEach(groups) { g in
                            NavigationLink {
                                ChannelListView(mail: g.email, query: query)
                            } label: {
                                MailRow(group: g)
                            }
                        }
                    }
                }
            }
            .navigationTitle("YT Manager")
            .searchable(text: $query, prompt: "Tìm mail, tên kênh, ghi chú…")
            .refreshable { await store.refreshAll() }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if store.refreshing {
                        ProgressView()
                    } else {
                        Button { Task { await store.refreshAll() } } label: { Image(systemName: "arrow.clockwise") }
                    }
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) { AddChannelView(initialEmail: "") }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        .alert("Thông báo",
               isPresented: Binding(get: { store.notice != nil },
                                    set: { if !$0 { store.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.notice ?? "")
        }
    }
}

@MainActor
struct StatsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let ch = store.channels
        let subs = ch.reduce(Int64(0)) { $0 + max($1.subscribers, 0) }
        let views = ch.reduce(Int64(0)) { $0 + max($1.views, 0) }
        let mails = Set(ch.map { $0.email }.filter { !$0.isEmpty }).count
        let on = ch.filter { $0.monetized == "yes" }.count

        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            StatCard(value: "\(mails)", label: "Mail")
            StatCard(value: "\(ch.count)", label: "Kênh")
            StatCard(value: "\(on)", label: "Đã bật kiếm tiền")
            StatCard(value: Fmt.num(subs), label: "Tổng đăng ký")
            StatCard(value: Fmt.num(views), label: "Tổng lượt xem")
            StatCard(value: Fmt.num(ch.reduce(Int64(0)) { $0 + max($1.videos, 0) }), label: "Tổng video")
        }
    }
}

struct StatCard: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct MailRow: View {
    let group: MailGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(group.email.isEmpty ? "⚠︎ Chưa gán mail" : "✉︎ " + group.email)
                .font(.body.weight(.semibold))
                .lineLimit(1)
            HStack(spacing: 8) {
                Text("\(group.channels.count) kênh")
                if group.monetizedCount > 0 {
                    Text("● \(group.monetizedCount) đã bật kiếm tiền").foregroundColor(.green)
                }
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Danh sách kênh

@MainActor
struct ChannelListView: View {
    @EnvironmentObject var store: Store
    let mail: String?      // nil = tất cả kênh
    let query: String
    @State private var showAdd = false

    private var title: String {
        guard let m = mail else { return "Tất cả kênh của tôi" }
        return m.isEmpty ? "Chưa gán mail" : m
    }

    private var shownGroups: [MailGroup] {
        let all = store.groups(query: query)
        if let m = mail { return all.filter { $0.email == m } }
        return all
    }

    var body: some View {
        List {
            ForEach(shownGroups) { g in
                Section {
                    ForEach(g.channels) { c in
                        NavigationLink {
                            ChannelDetailView(channelID: c.id)
                        } label: {
                            ChannelRow(channel: c)
                        }
                        .swipeActions {
                            Button(role: .destructive) { store.delete(id: c.id) } label: {
                                Label("Xoá", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    if mail == nil {
                        HStack {
                            Text(g.title)
                            Spacer()
                            Text("\(g.channels.count) kênh")
                        }
                    }
                }
            }
        }
        .overlay {
            if shownGroups.isEmpty {
                Text("Không có kênh nào").foregroundColor(.secondary)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refreshAll() }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if store.refreshing {
                    ProgressView()
                } else {
                    Button { Task { await store.refreshAll() } } label: { Image(systemName: "arrow.clockwise") }
                }
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) { AddChannelView(initialEmail: mail ?? "") }
    }
}

struct Avatar: View {
    let channel: Channel
    var size: CGFloat = 44

    var body: some View {
        AsyncImage(url: URL(string: channel.thumb)) { phase in
            if let img = phase.image {
                img.resizable().scaledToFill()
            } else {
                ZStack {
                    Color.gray.opacity(0.2)
                    Text(String(channel.title.prefix(1)))
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct MonetBadge: View {
    let value: String

    var body: some View {
        let color: Color = value == "yes" ? .green : (value == "pending" ? .orange : .gray)
        Text(Fmt.monetizedShort(value))
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color.opacity(0.18))
            .foregroundColor(color)
            .clipShape(Capsule())
    }
}

struct ChannelRow: View {
    let channel: Channel

    var body: some View {
        HStack(spacing: 12) {
            Avatar(channel: channel)
            VStack(alignment: .leading, spacing: 3) {
                Text(channel.title).font(.body.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(Fmt.subs(channel)) đăng ký · \(Fmt.num(channel.videos)) video")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    MonetBadge(value: channel.monetized)
                    if !channel.lastError.isEmpty {
                        Text("⚠︎ lỗi cập nhật").font(.caption2).foregroundColor(.red)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}
