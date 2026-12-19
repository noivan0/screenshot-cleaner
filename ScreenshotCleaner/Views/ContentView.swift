import SwiftUI

struct ContentView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var store: StoreService
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Int = {
        #if DEBUG
        return DemoSeed.isEnabled ? DemoSeed.initialTab : 0
        #else
        return 0
        #endif
    }()

    var body: some View {
        TabView(selection: $selectedTab) {
            LibraryView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.library", systemImage: "photo.on.rectangle")
                }
                .tag(0)
            SearchView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.search", systemImage: "magnifyingglass")
                }
                .tag(1)
            DuplicatesView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.duplicates", systemImage: "square.stack.3d.up")
                }
                .tag(2)
            VaultView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.vault", systemImage: "lock.shield")
                }
                .tag(3)
            SettingsView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.settings", systemImage: "gearshape")
                }
                .tag(4)
        }
        .tint(DS.accent)
        .task {
            // 권한 요청은 첫 화면의 설명과 함께 사용자가 누를 때만 한다.
            // 이미 허용된 경우에만 목록을 읽는다.
            if photoLibrary.authorization == .authorized
                || photoLibrary.authorization == .limited {
                await photoLibrary.loadScreenshots()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // 설정에서 사진 권한을 바꾸고 돌아온 경우를 따라잡는다.
            if phase == .active {
                Task { await photoLibrary.refreshAuthorization() }
            }
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView()
        }
    }
}
