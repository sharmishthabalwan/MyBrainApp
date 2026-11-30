import SwiftUI

@main
struct JotWatchApp: App {
    @StateObject private var model = WatchRecordingModel.fromLaunchArguments()

    var body: some Scene {
        WindowGroup {
            WatchHomeView(model: model)
                .task { await model.launch() }
        }
    }
}
