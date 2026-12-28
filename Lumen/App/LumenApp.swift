import SwiftUI
import SwiftData

@main
struct LumenApp: App {
    private let container: ModelContainer
    @State private var toast = ToastCenter()
    @State private var navigation = AppNavigation()
    @State private var auth = AuthStore()
    @StateObject private var entitlements = EntitlementStore.shared
    init() {
        let container = LumenSchema.container
        self.container = container

        // Must run before the first `@Query` so CI screenshots are not empty.
        // No-op for normal launches: the manager checks CI / UITEST_SEED first.
        MockDataManager.seedIfNeeded(container: container)
        StudyBuddyDataRepair.repair(container: container)
        MainActor.assumeIsolated {
            PhoneWatchSession.shared.start(container: container)
            _ = LumenNotificationService.shared
        }
    }

    var body: some Scene {
        WindowGroup {
            LaunchRoot()
                .environment(toast)
                .environment(navigation)
                .environment(auth)
                .environmentObject(entitlements)
                .modelContainer(container)
                .tint(.lumenAccent)
        }
    }
}

/// Hosts the splash overlay above the real UI. The splash ends on a white
/// frame; this root then fades that overlay out so Home appears gradually
/// even if the overlay would otherwise be removed in one step.
private struct LaunchRoot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLaunchSplash = true

    var body: some View {
        ZStack {
            LocalizedRoot {
                RootGate()
            }
            if showLaunchSplash {
                LaunchSplashView {
                    dismissSplash()
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
    }

    private func dismissSplash() {
        let animation: Animation = reduceMotion
            ? .easeOut(duration: 0.22)
            : .easeInOut(duration: 0.48)
        withAnimation(animation) {
            showLaunchSplash = false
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
            .lumenPreferenceEnvironment(preferences.first)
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
        .lumenAnimate(auth.isSignedIn)
        .lumenAnimate(auth.hasSkippedLogin)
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
