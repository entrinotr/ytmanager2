import SwiftUI

enum MonetFilter: String, CaseIterable, Identifiable {
    case all, yes, pending, no
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "Tất cả"
        case .yes: return "Đã bật kiếm tiền"
        case .pending: return "Chờ duyệt"
        case .no: return "Chưa bật"
        }
    }
}

enum SortKey: String, CaseIterable, Identifiable {
    case subs, views, name, recent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .subs: return "Nhiều đăng ký nhất"
        case .views: return "Nhiều lượt xem nhất"
        case .name: return "Tên A → Z"
        case .recent: return "Mới thêm gần đây"
        }
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.caption2)
            configuration.title
        }
    }
}

// MARK: - Danh sách kênh (theo mail hoặc tất cả)

@MainActor
struct ChannelListView: View {
    @EnvironmentObject var store: Store
    let mail: String?      // nil = tất cả kênh
    let query: String

    @State private var showAdd = false
    @State private var filter: MonetFilter = .all
    @State private var sort: SortKey = .subs
    @State private var pendingDelete: Channel?

    private var title: String {
        guard let m = mail else { return "Tất cả kênh của tôi" }
        return m.isEmpty ? "Chưa gán mail" : m
    }

    private func prepared(_ list: [Channel]) -> [Channel] {
        var l = list.filter { filter == .all || $0.monetized == filter.rawValue }
        switch sort {
        case .subs: l.sort { $0.subscribers > $1.subscribers }
        case .views: l.sort { $0.views > $1.views }
        case .name: l.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .recent: l.sort { $0.addedAt > $1.addedAt }
        }
        return l
    }

    private var scopeChannels: [Channel] {
        let all = store.groups(query: query)
        let base = mail == nil ? all : all.filter { $0.email == mail }
        return base.flatMap { $0.channels }
    }

    private var shownGroups: [MailGroup] {
        let all = store.groups(query: query)
        let base = mail == nil ? all : all.filter { $0.email == mail }
        return base
            .map { MailGroup(email: $0.email, channels: prepared($0.channels)) }
            .filter { !$0.channels.isEmpty }
    }

    var body: some View {
        let scope = scopeChannels
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    StatTile(icon: "tv.fill", value: "\(scope.count)", label: "Kênh")
                    StatTile(icon: "person.2.fill",
                             value: Fmt.short(scope.reduce(Int64(0)) { $0 + max($1.subscribers, 0) }),
                             label: "Đăng ký")
                    StatTile(icon: "checkmark.seal.fill",
                             value: "\(scope.filter { $0.monetized == "yes" }.count)",
                             label: "Bật kiếm tiền", tint: Theme.green)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MonetFilter.allCases) { f in
                            Chip(title: f.title, selected: filter == f) { filter = f }
                        }
                    }
                }

                if shownGroups.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "tray").font(.largeTitle).foregroundColor(.secondary)
                        Text("Không có kênh nào").font(.headline)
                        if filter != .all {
                            Text("Thử bỏ bộ lọc “\(filter.title)”.").font(.subheadline).foregroundColor(.secondary)
                        }
                    }
                    .padding(.top, 40)
                } else {
                    ForEach(shownGroups) { g in
                        VStack(spacing: 10) {
                            if mail == nil {
                                SectionTitle(text: g.title, trailing: "\(g.channels.count) kênh")
                            }
                            ForEach(g.channels) { c in
                                NavigationLink {
                                    ChannelDetailView(channelID: c.id)
                                } label: {
                                    ChannelCard(channel: c)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button { Task { await store.refresh(id: c.id) } } label: {
                                        Label("Cập nhật số liệu", systemImage: "arrow.clockwise")
                                    }
                                    Button(role: .destructive) { pendingDelete = c } label: {
                                        Label("Xoá khỏi danh sách", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refreshAll() }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if store.refreshing { ProgressView() }
                Button { showAdd = true } label: { Image(systemName: "plus") }
                Menu {
                    Picker("Sắp xếp", selection: $sort) {
                        ForEach(SortKey.allCases) { k in Text(k.title).tag(k) }
                    }
                    Button { Task { await store.refreshAll() } } label: {
                        Label("Cập nhật số liệu", systemImage: "arrow.clockwise")
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down.circle")
                }
            }
        }
        .sheet(isPresented: $showAdd) { AddChannelView(initialEmail: mail ?? "") }
        .confirmationDialog("Xoá kênh “\(pendingDelete?.title ?? "")”?",
                            isPresented: Binding(get: { pendingDelete != nil },
                                                 set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Xoá", role: .destructive) {
                if let c = pendingDelete { store.delete(id: c.id) }
                pendingDelete = nil
            }
            Button("Huỷ", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Chỉ xoá trong app, không ảnh hưởng kênh trên YouTube.")
        }
    }
}

struct ChannelCard: View {
    let channel: Channel

    var body: some View {
        HStack(spacing: 12) {
            Avatar(channel: channel, size: 54)
            VStack(alignment: .leading, spacing: 6) {
                Text(channel.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 10) {
                    Label(Fmt.shortSubs(channel), systemImage: "person.2.fill")
                    Label(Fmt.short(channel.views), systemImage: "eye.fill")
                    Label(Fmt.short(channel.videos), systemImage: "play.rectangle.fill")
                }
                .labelStyle(CompactLabelStyle())
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                HStack(spacing: 8) {
                    MonetBadge(value: channel.monetized)
                    if !channel.lastError.isEmpty {
                        Label("Lỗi cập nhật", systemImage: "exclamationmark.triangle.fill")
                            .labelStyle(CompactLabelStyle())
                            .font(.caption2)
                            .foregroundColor(.red)
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(.secondary)
        }
        .card()
    }
}
