import SwiftUI
import SwiftData

@main
struct LumenApp: App {
    private let container: ModelContainer
    @State private var toast = ToastCenter()
    @State private var navigation = AppNavigation()
    @State private var auth = AuthStore()
    @StateObject private var entitlements = EntitlementStore.shared
    @State private var showLaunchSplash = true

    init() {
        let container = LumenSchema.container
        self.container = container

        // Must run before the first `@Query` so CI screenshots are not empty.
        // No-op for normal launches: the manager checks CI / UITEST_SEED first.
        MockDataManager.seedIfNeeded(container: container)
        StudyBuddyDataRepair.repair(container: container)
        MainActor.assumeIsolated {
            PhoneWatchSession.shared.start(container: container)
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                LocalizedRoot {
                    RootGate()
                }
                if showLaunchSplash {
                    LaunchSplashView {
                        showLaunchSplash = false
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
            .environment(toast)
            .environment(navigation)
            .environment(auth)
            .environmentObject(entitlements)
            .modelContainer(container)
            .tint(.lumenAccent)
        }
    }
}

/// Applies the in-app language selection to every `LocalizedStringKey` (all
/// `Text`, `Button`, `Label`, `Section` literals) without a restart.
struct LocalizedRoot<Content: View>: View {
    @Query private var preferences: [AppPreferences]
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.locale, locale)
            .preferredColorScheme(appearance)
    }

    private var appearance: ColorScheme? {
        AppAppearance(rawValue: preferences.first?.appearanceRaw ?? "system")?.colorScheme
    }

    private var locale: Locale {
        guard let code = preferences.first?.languageCode, code != "system" else {
            return .autoupdatingCurrent
        }
        return Locale(identifier: code)
    }
}

/// Chooses between the launch login screen and the tabbed app. Guests may skip
/// the launch screen; signing out returns them here.
struct RootGate: View {
    @Environment(AuthStore.self) private var auth
    @StateObject private var documents = DocumentImportCoordinator.shared
    @StateObject private var paywall = PaywallCenter.shared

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
        .onOpenURL { url in
            documents.handle(url)
        }
        .sheet(item: $documents.pending) { document in
            DocumentImportSheet(document: document)
        }
        .sheet(isPresented: $paywall.isPresented) {
            LumenUnlimitedView(feature: paywall.feature)
                .presentationDetents([.large])
        }
    }
}
