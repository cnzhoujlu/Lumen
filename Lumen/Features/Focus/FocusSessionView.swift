import SwiftUI
import SwiftData
import UIKit
import Combine

// MARK: - Focus model helpers

enum FocusWidgetKind: String, CaseIterable, Identifiable {
    case assignment
    case exam
    case clock
    case current
    case progress
    case away
    case motivation
    case pomodoro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .assignment: return "最近作业"
        case .exam: return "最近考试"
        case .clock: return "时钟"
        case .current: return "当前事项"
        case .progress: return "专注进度"
        case .away: return "失焦统计"
        case .motivation: return "专注提示"
        case .pomodoro: return "番茄钟"
        }
    }

    var symbol: String {
        switch self {
        case .assignment: return "checkmark.seal"
        case .exam: return "graduationcap"
        case .clock: return "clock"
        case .current: return "play.circle"
        case .progress: return "circle.dashed"
        case .away: return "figure.walk"
        case .motivation: return "quote.bubble"
        case .pomodoro: return "timer"
        }
    }
}

struct FocusLaunch: Identifiable, Equatable {
    var id: String { "\(kind)-\(linkedID)-\(title)" }
    var title: String
    var kind: String
    var linkedID: String
}

enum FocusOrientation {
    static func lockLandscape() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        UIDevice.current.setValue(UIInterfaceOrientation.landscapeRight.rawValue, forKey: "orientation")
    }

    static func unlock() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        UIDevice.current.setValue(UIInterfaceOrientation.portrait.rawValue, forKey: "orientation")
    }
}

func focusClock(_ seconds: TimeInterval) -> String {
    let value = max(Int(seconds), 0)
    let hours = value / 3600
    let minutes = (value % 3600) / 60
    let secs = value % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, secs)
    }
    return String(format: "%02d:%02d", minutes, secs)
}

private func focusCountdown(_ target: Date, now: Date) -> String {
    let seconds = max(target.timeIntervalSince(now), 0)
    if seconds >= 86_400 {
        return "\(Int(seconds / 86_400)) 天"
    }
    return focusClock(seconds)
}

// MARK: - Focus session

struct FocusRunView: View {
    let launch: FocusLaunch
    let plannedMinutes: Int
    let onFinish: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var semesters: [Semester]
    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Query(sort: \Course.name) private var courses: [Course]
    @Query private var schedules: [ScheduleItem]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query(sort: \TripEvent.startDate) private var tripEvents: [TripEvent]
    @Query private var preferences: [AppPreferences]

    @State private var startedAt = Date()
    @State private var now = Date()
    @State private var awayStarted: Date?
    @State private var awaySeconds: TimeInterval = 0
    @State private var breaks = 0
    @State private var reasons: [String] = []
    @State private var pendingAway: TimeInterval = 0
    @State private var showReasonSheet = false
    @State private var showEndConfirm = false
    @State private var didAppear = false

    private var prefs: AppPreferences? { preferences.first }
    private var plannedSeconds: Int { max(plannedMinutes, 1) * 60 }
    private var elapsed: TimeInterval { max(now.timeIntervalSince(startedAt), 0) }
    private var focusedSeconds: TimeInterval { max(elapsed - awaySeconds, 0) }

    private var snapshot: LumenSnapshot {
        LumenSnapshot(
            semester: semesters.active,
            periods: periods,
            courses: courses,
            schedules: schedules,
            assignments: assignments,
            exams: exams,
            notices: notices,
            tripEvents: tripEvents,
            preferences: prefs
        )
    }

    private var leftKind: FocusWidgetKind { FocusWidgetKind(rawValue: prefs?.focusLeftWidget ?? "") ?? .assignment }
    private var centerKind: FocusWidgetKind { FocusWidgetKind(rawValue: prefs?.focusCenterWidget ?? "") ?? .clock }
    private var rightKind: FocusWidgetKind { FocusWidgetKind(rawValue: prefs?.focusRightWidget ?? "") ?? .exam }
    private var accent: Color { Color.lumenAccent(prefs?.focusAccentKey ?? "blue") }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                FocusBackground(style: prefs?.focusBackgroundKey ?? "midnight")

                VStack(spacing: 0) {
                    topBar
                    if geometry.size.width > geometry.size.height {
                        HStack(spacing: 0) {
                            widget(leftKind, center: false)
                            focusDivider
                            widget(centerKind, center: true)
                            focusDivider
                            widget(rightKind, center: false)
                        }
                    } else {
                        VStack(spacing: 0) {
                            widget(leftKind, center: false)
                            focusDivider
                            widget(centerKind, center: true)
                            focusDivider
                            widget(rightKind, center: false)
                        }
                    }
                    bottomBar
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 18)
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .interactiveDismissDisabled()
        .onAppear {
            guard !didAppear else { return }
            didAppear = true
            startedAt = .now
            now = .now
            UIApplication.shared.isIdleTimerDisabled = true
            FocusOrientation.lockLandscape()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            FocusOrientation.unlock()
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                guard let start = awayStarted else { return }
                awayStarted = nil
                let delta = Date().timeIntervalSince(start)
                guard delta >= Double(prefs?.focusGlobalGraceSeconds ?? 15) else { return }
                if prefs?.focusAutoForgive == true {
                    pendingAway = delta
                    showReasonSheet = true
                } else {
                    commitAway(delta, reason: "未填写")
                }
            } else if awayStarted == nil {
                awayStarted = .now
            }
        }
        .sheet(isPresented: $showReasonSheet) {
            FocusReasonSheet(reasons: prefs?.focusReasons ?? []) { reason, forgive in
                if forgive {
                    pendingAway = 0
                } else {
                    commitAway(pendingAway, reason: reason)
                }
                showReasonSheet = false
            }
            .presentationDetents([.medium])
        }
        .confirmationDialog("结束本次专注？", isPresented: $showEndConfirm, titleVisibility: .visible) {
            Button("结束并查看统计", role: .destructive) { finish() }
            Button("继续专注", role: .cancel) {}
        } message: {
            Text("已专注 \(focusClock(focusedSeconds))，失焦 \(focusClock(awaySeconds))。")
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            HStack(spacing: 8) {
                Circle().fill(Color.lumenMint).frame(width: 7, height: 7)
                Text("专注中")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.65))
            }
            Spacer()
            Text(focusClock(elapsed))
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
            Spacer()
            Button {
                showEndConfirm = true
            } label: {
                Text("结束")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.75))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
    }

    private static func clockText(_ date: Date, prefs: AppPreferences?) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = .autoupdatingCurrent
        let seconds = prefs?.focusShowSeconds ?? true
        if prefs?.focusClock24h == false {
            formatter.dateFormat = seconds ? "h:mm:ss a" : "h:mm a"
        } else {
            formatter.dateFormat = seconds ? "HH:mm:ss" : "HH:mm"
        }
        return formatter.string(from: date)
    }

    private var bottomBar: some View {
        HStack {
            Text(launch.title)
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.38))
                .lineLimit(1)
            Spacer()
            if breaks > 0 {
                Text("失焦 \(breaks) 次")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenCoral.opacity(0.85))
            }
            Text("\(plannedMinutes) 分钟计划")
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.35))
        }
    }

    private var focusDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(width: 1)
            .padding(.vertical, 8)
    }

    private func widget(_ kind: FocusWidgetKind, center: Bool) -> some View {
        VStack(alignment: center ? .center : .leading, spacing: 10) {
            Label(kind.title, systemImage: kind.symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.35))
            Spacer(minLength: 0)
            widgetContent(kind)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: center ? .center : .leading)
        .padding(.horizontal, 22)
    }

    @ViewBuilder
    private func widgetContent(_ kind: FocusWidgetKind) -> some View {
        switch kind {
        case .assignment:
            if let assignment = ScheduleEngine.pendingAssignments(snapshot, now: now).first {
                VStack(alignment: .leading, spacing: 8) {
                    Text(assignment.title)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(assignment.effectiveCourseName)
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.45))
                    Text(focusCountdown(assignment.dueDateTime, now: now))
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenAccent)
                    Text("距截止")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.35))
                }
            } else {
                placeholder("没有待完成作业")
            }

        case .exam:
            if let exam = ScheduleEngine.pendingExams(snapshot, now: now).first {
                VStack(alignment: .trailing, spacing: 8) {
                    Text(exam.title)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(exam.effectiveCourseName)
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.45))
                    Text(focusCountdown(exam.startDateTime, now: now))
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenViolet)
                    Text("距考试")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.35))
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                placeholder("没有待考试")
            }

        case .clock:
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                VStack(spacing: 6) {
                    Text(Self.clockText(timeline.date, prefs: prefs))
                        .font(.system(size: 58, weight: .thin, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .allowsTightening(true)
                    Text(timeline.date.formatted(date: .long, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.4))
                    if let current = ScheduleEngine.homeAgenda(snapshot, now: now).first(where: { $0.isCurrent }) {
                        Text(current.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.65))
                            .lineLimit(1)
                    } else {
                        Text(launch.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity)
            }

        case .current:
            VStack(spacing: 8) {
                Text(launch.title)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(launch.kind == "course" ? "课程专注" : launch.kind == "study" ? "学习日程" : "自由专注")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.4))
            }
            .frame(maxWidth: .infinity)

        case .progress:
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: min(focusedSeconds / Double(plannedSeconds), 1))
                    .stroke(accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text(focusClock(focusedSeconds))
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("已专注")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.35))
                }
            }
            .frame(width: 150, height: 150)

        case .away:
            VStack(spacing: 6) {
                Text(focusClock(awaySeconds))
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(awaySeconds > 0 ? Color.lumenCoral : Color.white)
                Text("Out Of Focus")
                    .font(.caption2)
                    .foregroundStyle(Color.white.opacity(0.35))
                Text("\(breaks) 次失焦")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.45))
            }

        case .motivation:
            Text("先做完，再做好。\n这一小时只属于你自己。")
                .font(.system(size: 26, weight: .medium, design: .serif))
                .foregroundStyle(Color.white.opacity(0.82))
                .multilineTextAlignment(.center)
                .lineSpacing(8)
                .frame(maxWidth: .infinity)

        case .pomodoro:
            PomodoroDeskWidget()
        }
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Color.white.opacity(0.35))
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func commitAway(_ seconds: TimeInterval, reason: String) {
        awaySeconds += seconds
        if seconds >= Double(prefs?.focusBreakSeconds ?? 60) {
            breaks += 1
        }
        if !reason.isEmpty { reasons.append(reason) }
        pendingAway = 0
    }

    private func finish() {
        let focused = Int(focusedSeconds)
        let target = Int(Double(plannedSeconds) * 0.7)
        let record = FocusSessionRecord(
            title: launch.title,
            linkedKind: launch.kind,
            linkedID: launch.linkedID,
            startedAt: startedAt,
            endedAt: .now,
            plannedSeconds: plannedSeconds,
            focusedSeconds: focused,
            awaySeconds: Int(awaySeconds),
            breaks: breaks,
            reasons: reasons.joined(separator: "；"),
            completed: focused >= target
        )
        context.insert(record)
        try? context.save()
        onFinish(record.id)
    }
}

// MARK: - Reason sheet
private struct PomodoroDeskWidget: View {
    @StateObject private var store = PomodoroStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            VStack(spacing: 6) {
                Text(focusClock(store.remaining(at: timeline.date)))
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(store.phase.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(store.phase.color)
                Text(store.isRunning ? "进行中" : "已暂停")
                    .font(.caption2)
                    .foregroundStyle(Color.white.opacity(0.35))
            }
        }
    }
}

private struct FocusReasonSheet: View {
    let reasons: [String]
    let onDone: (String, Bool) -> Void

    @State private var custom = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("刚才离开了一会儿。这次算失焦吗？")
                    .font(.headline)
                Text("选择一个理由，或选择“这次不算”。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)

                ForEach(reasons, id: \.self) { reason in
                    Button {
                        onDone(reason, false)
                        dismiss()
                    } label: {
                        HStack {
                            Text(reason)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                        }
                        .foregroundStyle(Color.lumenInk)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    LumenHairline()
                }

                TextField("其他理由", text: $custom)
                    .textFieldStyle(.roundedBorder)

                Button("使用这个理由") {
                    onDone(custom.isEmpty ? "其他" : custom, false)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)

                Button("这次不算") {
                    onDone("", true)
                    dismiss()
                }
                .buttonStyle(.bordered)
            }
            .padding(LumenSpacing.lg)
            .navigationTitle("失焦记录")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Background

private struct FocusBackground: View {
    let style: String
    @State private var glow = false

    private var colors: [Color] {
        switch style {
        case "ocean": return [Color(hex: 0x050B12), Color(hex: 0x0A1B2A), Color(hex: 0x061018)]
        case "forest": return [Color(hex: 0x050B08), Color(hex: 0x0C1B12), Color(hex: 0x07100C)]
        default: return [Color(hex: 0x05070B), Color(hex: 0x0A1418), Color(hex: 0x060A08)]
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.lumenAccent.opacity(glow ? 0.16 : 0.08))
                .frame(width: 420, height: 420)
                .blur(radius: 110)
                .offset(x: -180, y: -120)
            Circle()
                .fill(Color.lumenViolet.opacity(glow ? 0.10 : 0.05))
                .frame(width: 380, height: 380)
                .blur(radius: 120)
                .offset(x: 200, y: 140)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
    }
}
