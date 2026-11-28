import SwiftUI
import SwiftData

@main
struct LumenApp: App {
    private let container: ModelContainer
    @State private var toast = ToastCenter()
    @State private var navigation = AppNavigation()
    @State private var auth = AuthStore()

    init() {
        let container = LumenSchema.container
        self.container = container

        // Must run before the first `@Query` so CI screenshots are not empty.
        // No-op for normal launches: the manager checks CI / UITEST_SEED first.
        MockDataManager.seedIfNeeded(container: container)
    }

    var body: some Scene {
        WindowGroup {
            RootGate()
                .environment(toast)
                .environment(navigation)
                .environment(auth)
                .modelContainer(container)
                .tint(.lumenAccent)
        }
    }
}

/// Chooses between the launch login screen and the tabbed app. Guests may skip
/// the launch screen; signing out returns them here.
struct RootGate: View {
    @Environment(AuthStore.self) private var auth

    var body: some View {
        Group {
            if auth.isSignedIn || auth.hasSkippedLogin {
                MainTabView()
            } else {
                LoginView(context: .onboarding)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: auth.isSignedIn)
        .animation(.easeInOut(duration: 0.2), value: auth.hasSkippedLogin)
    }
}
