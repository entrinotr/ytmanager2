import SwiftUI

// MARK: - Màn hình chính

@MainActor
struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var showAdd = false
    @State private var showSettings = false

    private var groups: [MailGroup] { store.groups(query: query) }
    private var shownCount: Int { groups.reduce(0) { $0 + $1.channels.count } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    SummaryCard()

                    if store.channels.isEmpty {
                        EmptyHome(onAdd: { showAdd = true }, onSettings: { showSettings = true })
                    } else if groups.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").font(.largeTitle).foregroundColor(.secondary)
                            Text("Không tìm thấy kết quả").font(.headline)
                            Text("Thử từ khoá khác (mail, tên kênh hoặc ghi chú).")
                                .font(.subheadline).foregroundColor(.secondary)
                        }
                        .padding(.top, 40)
                    } else {
                        NavigationLink {
                            ChannelListView(mail: nil, query: query)
                        } label: {
                            AllChannelsCard(count: shownCount, mailCount: groups.count)
                        }
                        .buttonStyle(.plain)

                        SectionTitle(text: "Mail quản lý", trailing: "\(groups.count) mail")

                        ForEach(groups) { g in
                            NavigationLink {
                                ChannelListView(mail: g.email, query: query)
                            } label: {
                                MailCard(group: g)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("YT Manager")
            .searchable(text: $query, prompt: "Tìm mail, tên kênh, ghi chú…")
            .refreshable { await store.refreshAll() }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill") }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if store.refreshing {
                        ProgressView()
                    } else {
                        Button { Task { await store.refreshAll() } } label: { Image(systemName: "arrow.clockwise") }
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button { showAdd = true } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.bold))
                        .foregroundColor(.white)
                        .frame(width: 58, height: 58)
                        .background(Theme.red)
                        .clipShape(Circle())
                        .shadow(color: Color.black.opacity(0.25), radius: 8, x: 0, y: 4)
                }
                .padding(.trailing, 20)
                .padding(.bottom, 24)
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

// MARK: - Thẻ tổng quan

@MainActor
struct SummaryCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let ch = store.channels
        let subs = ch.reduce(Int64(0)) { $0 + max($1.subscribers, 0) }
        let views = ch.reduce(Int64(0)) { $0 + max($1.views, 0) }
        let videos = ch.reduce(Int64(0)) { $0 + max($1.videos, 0) }
        let mails = Set(ch.map { $0.email }.filter { !$0.isEmpty }).count
        let on = ch.filter { $0.monetized == "yes" }.count
        let latest = ch.map { $0.updatedAt }.filter { !$0.isEmpty }.max() ?? ""

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Tổng quan").font(.subheadline.weight(.semibold)).foregroundColor(.white.opacity(0.75))
                Spacer()
                if store.refreshing {
                    HStack(spacing: 6) {
                        ProgressView().tint(.white)
                        Text("Đang cập nhật…").font(.caption).foregroundColor(.white.opacity(0.85))
                    }
                } else if !latest.isEmpty {
                    Text("Cập nhật \(Fmt.date(latest))").font(.caption2).foregroundColor(.white.opacity(0.65))
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.num(subs))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("người đăng ký trên tất cả kênh").font(.footnote).foregroundColor(.white.opacity(0.7))
            }

            HStack(spacing: 0) {
                MiniStat(icon: "eye.fill", value: Fmt.num(views), label: "Lượt xem")
                MiniStat(icon: "play.rectangle.fill", value: Fmt.num(videos), label: "Video")
                MiniStat(icon: "tv.fill", value: "\(ch.count)", label: "Kênh")
                MiniStat(icon: "checkmark.seal.fill", value: "\(on)", label: "Bật kiếm tiền")
            }

            HStack(spacing: 6) {
                Image(systemName: "envelope.fill").font(.caption)
                Text("\(mails) mail quản lý").font(.caption.weight(.medium))
            }
            .foregroundColor(.white.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.12))
            .clipShape(Capsule())
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.headerGradient)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct MiniStat: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.caption).foregroundColor(.white.opacity(0.7))
            Text(value).font(.subheadline.bold()).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.caption2).foregroundColor(.white.opacity(0.65)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Thẻ "Tất cả kênh" và thẻ mail

struct AllChannelsCard: View {
    let count: Int
    let mailCount: Int

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "tray.full.fill")
                .font(.title3)
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Theme.red)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Tất cả kênh của tôi").font(.headline)
                Text("\(count) kênh · \(mailCount) mail").font(.subheadline).foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(.secondary)
        }
        .card()
    }
}

struct MailCard: View {
    let group: MailGroup

    var body: some View {
        let subs = group.channels.reduce(Int64(0)) { $0 + max($1.subscribers, 0) }
        HStack(spacing: 12) {
            HStack(spacing: -14) {
                ForEach(Array(group.channels.prefix(3))) { c in
                    Avatar(channel: c, size: 40)
                        .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                }
            }
            .frame(minWidth: 40, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text(group.email.isEmpty ? "Chưa gán mail" : group.email)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .foregroundColor(group.email.isEmpty ? Theme.orange : Color.primary)
                HStack(spacing: 8) {
                    Text("\(group.channels.count) kênh")
                    Text("·")
                    Text("\(Fmt.num(subs)) đăng ký")
                }
                .font(.caption)
                .foregroundColor(.secondary)
                if group.monetizedCount > 0 {
                    Text("✓ \(group.monetizedCount)/\(group.channels.count) đã bật kiếm tiền")
                        .font(.caption.weight(.medium))
                        .foregroundColor(Theme.green)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(.secondary)
        }
        .card()
    }
}

// MARK: - Màn hình trống

struct EmptyHome: View {
    let onAdd: () -> Void
    let onSettings: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "play.rectangle.on.rectangle.fill")
                .font(.system(size: 46))
                .foregroundColor(Theme.red)
            Text("Bắt đầu quản lý kênh của bạn").font(.title3.bold())
            VStack(alignment: .leading, spacing: 8) {
                StepRow(n: "1", text: "Vào Cài đặt, dán YouTube API key")
                StepRow(n: "2", text: "Bấm Thêm kênh, dán link kênh YouTube")
                StepRow(n: "3", text: "Nhập mail quản lý — kênh tự gom theo mail")
            }
            Button(action: onAdd) {
                Label("Thêm kênh đầu tiên", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            Button(action: onSettings) {
                Label("Nhập dữ liệu / Đồng bộ Google Drive", systemImage: "arrow.down.doc")
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct StepRow: View {
    let n: String
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Text(n)
                .font(.caption.bold())
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(Theme.navy)
                .clipShape(Circle())
            Text(text).font(.subheadline)
        }
    }
}
