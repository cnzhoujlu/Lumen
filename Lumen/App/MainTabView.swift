import SwiftUI
import SwiftData

/// The app shell: four top-level places in a native `TabView`, each with its own
/// navigation stack so state survives tab switches. Glass appears once, on the
/// floating quick-add control — the functional layer only.
struct MainTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ToastCenter.self) private var toast
    @Environment(AppNavigation.self) private var navigation
    @Environment(AuthStore.self) private var auth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var quickAddPresented = false
    @State private var didSeed = false
    @State private var studySyncForegroundTask: Task<Void, Never>?

    var body: some View {
        @Bindable var navigation = navigation

        ZStack(alignment: .bottom) {
            TabView(selection: $navigation.tab) {
                NavigationStack(path: $navigation.homePath) {
                    HomeScreen()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.symbol) }
                .tag(AppTab.home)

                NavigationStack(path: $navigation.timelinePath) {
                    TimelineScreen()
                        .lumenAdaptivePage()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.timeline.title, systemImage: AppTab.timeline.symbol) }
                .tag(AppTab.timeline)

                NavigationStack(path: $navigation.studybuddyPath) {
                    StudybuddyHomeView()
                        .lumenAdaptivePage()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.studybuddy.title, systemImage: AppTab.studybuddy.symbol) }
                .tag(AppTab.studybuddy)

                NavigationStack(path: $navigation.toolsPath) {
                    ToolsScreen()
                        .lumenAdaptivePage()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.tools.title, systemImage: AppTab.tools.symbol) }
                .tag(AppTab.tools)

                NavigationStack(path: $navigation.settingsPath) {
                    SettingsScreen()
                        .lumenAdaptivePage(maxWidth: 980)
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.symbol) }
                .tag(AppTab.settings)
            }
            .tint(Color.lumenAccent)
            .dynamicTypeSize(typeRange)

            if isAtRoot {
                HStack {
                    Spacer()
                    GlassFloatingButton(accessibilityLabel: "快速添加") {
                        quickAddPresented = true
                    }
                    .accessibilityHint("添加作业、考试、日程、旅程或通知")
                    .padding(.trailing, LumenSpacing.xl)
                    .padding(.bottom, 78)
                }
                .transition(.opacity)
            }

            if let message = toast.message {
                ToastBanner(text: message)
                    .padding(.bottom, 150)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .lumenAnimate(isAtRoot)
        .lumenAnimate(toast.message)
        .sheet(isPresented: $quickAddPresented) {
            QuickAddSheet { route in
                quickAddPresented = false
                push(route)
            }
        }
        .task {
            guard !didSeed else { return }
            didSeed = true
            LumenSeeder.seedIfNeeded(context)
            VocabSeeder.seedIfNeeded(context)
            await syncNow()
            await autoSeedForReviewer()
            if let allExams = try? context.fetch(FetchDescriptor<Exam>()) {
                ExamLifecycle.markOverdueDone(exams: allExams, context: context)
            }
            await LumenNotificationService.shared.refresh(context: context)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                EntitlementStore.shared.refreshEntitlement()
                PhoneWatchSession.shared.publishSnapshot()
                Task {
                    await syncNow()
                    if let allExams = try? context.fetch(FetchDescriptor<Exam>()) {
                        ExamLifecycle.markOverdueDone(exams: allExams, context: context)
                    }
                    await LumenNotificationService.shared.refresh(context: context)
                }
            } else if phase == .background {
                Task { await LumenNotificationService.shared.refresh(context: context) }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            studySyncForegroundTask?.cancel()
            studySyncForegroundTask = nil
            guard phase == .active else { return }
            // The sync page owns foreground/auto-sync while it is visible.
            if isStudySyncPageVisible {
                return
            }
            studySyncForegroundTask = Task {
                await StudySyncStore.shared.autoSyncIfNeeded(context: context)
            }
        }
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if signedIn {
                Task { await syncNow() }
            }
        }
    }

    private var typeRange: ClosedRange<DynamicTypeSize> {
        if horizontalSizeClass == .regular {
            return DynamicTypeSize.xLarge ... DynamicTypeSize.accessibility5
        }
        return DynamicTypeSize.large ... DynamicTypeSize.accessibility5
    }

    private func syncNow() async {
        guard let userID = auth.session?.userID else { return }
        await CloudSyncService.shared.sync(
            context: context,
            userID: userID,
            provider: auth.session?.provider.rawValue ?? ""
        )
    }

    /// App Review convenience: a server-flagged reviewer account gets demo data
    /// automatically when the account has no local courses yet.
    private func autoSeedForReviewer() async {
        guard await CloudSyncService.shared.isDeveloperAccount() else { return }
        let count = (try? context.fetchCount(FetchDescriptor<Course>())) ?? 0
        guard count == 0 else { return }
        MockDataManager.seed(into: context, options: .all)
        try? context.save()
    }

    private func push(_ route: Route) {
        switch navigation.tab {
        case .home: navigation.homePath.append(route)
        case .timeline: navigation.timelinePath.append(route)
        case .studybuddy: navigation.studybuddyPath.append(route)
        case .tools: navigation.toolsPath.append(route)
        case .settings: navigation.settingsPath.append(route)
        }
    }

    /// The quick-add button only belongs to the four root screens; on a pushed
    /// detail page it would float over the content and duplicate the toolbar.
    private var isAtRoot: Bool {
        switch navigation.tab {
        case .home: return navigation.homePath.isEmpty
        case .timeline: return navigation.timelinePath.isEmpty
        case .studybuddy: return navigation.studybuddyPath.isEmpty
        case .tools: return navigation.toolsPath.isEmpty
        case .settings: return navigation.settingsPath.isEmpty
        }
    }

    private var isStudySyncPageVisible: Bool {
        navigation.tab == .studybuddy && navigation.studybuddyPath.contains(.studySync)
    }
}

struct ToastBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.lumenInk)
            .padding(.horizontal, LumenSpacing.xl)
            .frame(minHeight: 44)
            .lumenGlass(Capsule(), material: .thinMaterial)
            .accessibilityAddTraits(.isStaticText)
    }
}
