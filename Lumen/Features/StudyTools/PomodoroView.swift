import SwiftUI
import Combine

// MARK: - Pomodoro

final class PomodoroStore: ObservableObject {
    enum Phase: String, CaseIterable, Identifiable {
        case focus
        case shortBreak
        case longBreak

        var id: String { rawValue }

        var title: String {
            switch self {
            case .focus: return "专注"
            case .shortBreak: return "短休息"
            case .longBreak: return "长休息"
            }
        }

        var color: Color {
            switch self {
            case .focus: return .lumenAccent
            case .shortBreak: return .lumenMint
            case .longBreak: return .lumenViolet
            }
        }
    }

    static let shared = PomodoroStore()

    @Published var focusMinutes = 25
    @Published var shortBreakMinutes = 5
    @Published var longBreakMinutes = 15
    @Published var phase: Phase = .focus
    @Published var startedAt: Date?
    @Published var pausedRemaining: TimeInterval?
    @Published var completedToday = 0

    var isRunning: Bool { startedAt != nil }

    var duration: TimeInterval {
        switch phase {
        case .focus: return TimeInterval(max(focusMinutes, 1) * 60)
        case .shortBreak: return TimeInterval(max(shortBreakMinutes, 1) * 60)
        case .longBreak: return TimeInterval(max(longBreakMinutes, 1) * 60)
        }
    }

    func remaining(at date: Date = .now) -> TimeInterval {
        if let startedAt {
            return max(duration - date.timeIntervalSince(startedAt), 0)
        }
        if let pausedRemaining {
            return pausedRemaining
        }
        return duration
    }

    func progress(at date: Date = .now) -> Double {
        guard duration > 0 else { return 0 }
        return min(max(1 - remaining(at: date) / duration, 0), 1)
    }

    func start(at date: Date = .now) {
        if let pausedRemaining {
            startedAt = date.addingTimeInterval(-(duration - pausedRemaining))
            self.pausedRemaining = nil
        } else {
            startedAt = date
            pausedRemaining = nil
        }
    }

    func pause(at date: Date = .now) {
        guard startedAt != nil else { return }
        pausedRemaining = remaining(at: date)
        startedAt = nil
    }

    func reset() {
        startedAt = nil
        pausedRemaining = nil
        phase = .focus
    }

    func skip() {
        advance(after: phase)
    }

    func tick(at date: Date = .now) {
        guard startedAt != nil, remaining(at: date) <= 0 else { return }
        if phase == .focus {
            completedToday += 1
            advance(after: .focus)
        } else {
            advance(after: phase)
        }
    }

    private func advance(after current: Phase) {
        startedAt = nil
        pausedRemaining = nil
        switch current {
        case .focus:
            phase = completedToday % 4 == 0 ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            phase = .focus
        }
    }
}

struct PomodoroView: View {
    @StateObject private var store = PomodoroStore.shared
    @State private var now = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 54

    var body: some View {
        ScrollView {
            VStack(spacing: LumenSpacing.xl) {
                phaseHeader
                timerCard
                controls
                durationSettings
                Text("番茄钟只做计时与记录，不会限制你打开其他 App。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("番茄钟")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { value in
            now = value
            store.tick(at: value)
        }
    }

    private var phaseHeader: some View {
        HStack(spacing: LumenSpacing.sm) {
            ForEach(PomodoroStore.Phase.allCases) { phase in
                Text(phase.title)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(
                        Capsule().fill(store.phase == phase ? phase.color.opacity(0.16) : Color.lumenSurfaceAlt)
                    )
                    .foregroundStyle(store.phase == phase ? phase.color : Color.lumenInkSecondary)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: store.phase)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前阶段 \(store.phase.title)")
    }

    private var timerCard: some View {
        VStack(spacing: LumenSpacing.md) {
            ZStack {
                Circle()
                    .stroke(Color.lumenDivider, lineWidth: 12)
                Circle()
                    .trim(from: 0, to: store.progress(at: now))
                    .stroke(store.phase.color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .linear(duration: 0.25), value: store.progress(at: now))

                VStack(spacing: 4) {
                    Text(focusClock(store.remaining(at: now)))
                        .font(.system(size: clockSize, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .monospacedDigit()
                        .foregroundStyle(Color.lumenInk)
                    Text(store.phase.title)
                        .font(.caption)
                        .foregroundStyle(store.phase.color)
                }
            }
            .frame(width: 230, height: 230)

            Text("今日完成 \(store.completedToday) 个番茄")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity)
        .lumenCard()
    }

    private var controls: some View {
        HStack(spacing: LumenSpacing.sm) {
            Button {
                LumenHaptic.light()
                store.reset()
            } label: {
                Label("重置", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(LiquidGlassButtonStyle(level: .secondary, height: 48))

            Button {
                LumenHaptic.light()
                if store.isRunning {
                    store.pause()
                } else {
                    store.start()
                }
            } label: {
                Label(store.isRunning ? "暂停" : "开始", systemImage: store.isRunning ? "pause.fill" : "play.fill")
            }
            .buttonStyle(LiquidGlassButtonStyle(level: .primary, tint: store.phase.color, height: 48))

            Button {
                LumenHaptic.selection()
                store.skip()
            } label: {
                Label("跳过", systemImage: "forward.end")
            }
            .buttonStyle(LiquidGlassButtonStyle(level: .secondary, height: 48))
        }
    }

    private var durationSettings: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("时长")
                .font(.headline)
            Stepper(value: $store.focusMinutes, in: 5...90, step: 5) {
                LabeledContent("专注", value: "\(store.focusMinutes) 分钟")
            }
            Stepper(value: $store.shortBreakMinutes, in: 1...30, step: 1) {
                LabeledContent("短休息", value: "\(store.shortBreakMinutes) 分钟")
            }
            Stepper(value: $store.longBreakMinutes, in: 5...60, step: 5) {
                LabeledContent("长休息", value: "\(store.longBreakMinutes) 分钟")
            }
        }
        .lumenCard()
    }
}
