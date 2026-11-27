import SwiftUI
import SwiftData

@main
struct LumenApp: App {
    private let container = LumenSchema.container
    @State private var toast = ToastCenter()
    @State private var navigation = AppNavigation()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(toast)
                .environment(navigation)
                .modelContainer(container)
                .tint(.lumenAccent)
        }
    }
}
