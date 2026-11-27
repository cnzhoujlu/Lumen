import SwiftUI
import SwiftData

@main
struct LumenApp: App {
    private let container = LumenSchema.container
    @State private var toast = ToastCenter()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(toast)
                .modelContainer(container)
                .tint(.lumenAccent)
        }
    }
}
