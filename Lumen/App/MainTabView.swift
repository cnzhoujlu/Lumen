import SwiftUI
import SwiftData

/// The app shell: four top-level places in a native `TabView`, each with its own
/// navigation stack so state survives tab switches. Glass appears once, on the
/// floating quick-add control — the functional layer only.
struct MainTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast

    @State private var tab: AppTab = .home
    @State private var homePath: [Route] = []
    @State private var timelinePath: [Route] = []
    @State private var toolsPath: [Route] = []
    @State private var settingsPath: [Route] = []
    @State private var quickAddPresented = false
    @State private var didSeed = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $tab) {
                NavigationStack(path: $homePath) {
                    HomeScreen()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.symbol) }
                .tag(AppTab.home)

                NavigationStack(path: $timelinePath) {
                    TimelineScreen()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.timeline.title, systemImage: AppTab.timeline.symbol) }
                .tag(AppTab.timeline)

                NavigationStack(path: $toolsPath) {
                    ToolsScreen()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.tools.title, systemImage: AppTab.tools.symbol) }
                .tag(AppTab.tools)

                NavigationStack(path: $settingsPath) {
                    SettingsScreen()
                        .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                }
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.symbol) }
                .tag(AppTab.settings)
            }
            .tint(Color.lumenAccent)

            HStack {
                Spacer()
                GlassFloatingButton(accessibilityLabel: "快速添加") {
                    quickAddPresented = true
                }
                .padding(.trailing, LumenSpacing.xl)
                .padding(.bottom, 78)
            }

            if let message = toast.message {
                ToastBanner(text: message)
                    .padding(.bottom, 150)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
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
        }
    }

    private func push(_ route: Route) {
        switch tab {
        case .home: homePath.append(route)
        case .timeline: timelinePath.append(route)
        case .tools: toolsPath.append(route)
        case .settings: settingsPath.append(route)
        }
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
