import SwiftUI

struct ContentView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var store: StoreService

    var body: some View {
        TabView {
            LibraryView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.library", systemImage: "photo.on.rectangle")
                }
            SearchView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.search", systemImage: "magnifyingglass")
                }
            SettingsView(showingPaywall: $showingPaywall)
                .tabItem {
                    Label("tab.settings", systemImage: "gearshape")
                }
        }
        .task {
            if photoLibrary.authorization == .notDetermined {
                await photoLibrary.requestAuthorization()
            } else if photoLibrary.authorization == .authorized || photoLibrary.authorization == .limited {
                await photoLibrary.loadScreenshots()
            }
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView()
        }
    }
}
