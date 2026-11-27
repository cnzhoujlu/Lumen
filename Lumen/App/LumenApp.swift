import SwiftUI
import SwiftData

@main
struct LumenApp: App {
    private let container: ModelContainer
    @State private var toast = ToastCenter()
    @State private var navigation = AppNavigation()

    init() {
        let container = LumenSchema.container
        self.container = container

        // Must run before the first `@Query` so CI screenshots are not empty.
        // No-op for normal launches: the manager checks CI / UITEST_SEED first.
        MockDataManager.seedIfNeeded(container: container)
    }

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
