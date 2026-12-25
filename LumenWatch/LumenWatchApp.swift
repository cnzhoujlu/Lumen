import SwiftUI

@main
struct LumenWatchApp: App {
    @StateObject private var session = WatchSession.shared

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environmentObject(session)
                .onAppear {
                    session.start()
                }
        }
    }
}
