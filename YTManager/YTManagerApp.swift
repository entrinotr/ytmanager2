import SwiftUI

@main
struct YTManagerApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.red)
                // Mỗi lần mở app: tự cập nhật số liệu tất cả kênh
                .task {
                    store.pullSyncIfConfigured()
                    await store.autoRefreshIfNeeded(force: true)
                }
                // Quay lại app sau > 30 phút cũng tự cập nhật
                .onChange(of: phase) { newPhase in
                    if newPhase == .active {
                        Task { await store.autoRefreshIfNeeded() }
                    }
                }
        }
    }
}
