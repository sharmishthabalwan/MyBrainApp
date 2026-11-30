import SwiftUI

@main
struct MyBrainApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = LibraryStore()

    var body: some Scene {
        WindowGroup {
            TabView {
                LibraryView(store: store)
                    .tabItem { Label("All", image: "tab-all") }
                AreasTabView(store: store)
                    .tabItem { Label("Areas", image: "tab-areas") }
                NavigationStack {
                    InsightsTabView(store: store)
                }
                .tabItem { Label("Insights", image: "tab-insights") }
            }
            .tint(Color(red: 243 / 255, green: 61 / 255, blue: 103 / 255))
            .preferredColorScheme(.light)
            .task { await store.load() }
            .task { await ObsidianFolderLaunchCheck.shared.runOnce(scope: store.preferenceScope) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await store.importShares() }
                } else {
                    Task { await store.cancelTranscription() }
                }
            }
        }
    }
}
