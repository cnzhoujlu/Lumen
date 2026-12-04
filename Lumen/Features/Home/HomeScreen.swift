import Foundation
import SwiftUI
import SwiftData
import Combine

struct HomeScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AuthStore.self) private var auth
    @Query private var semesters: [Semester]
    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Query(sort: \Course.name) private var courses: [Course]
    @Query private var schedules: [ScheduleItem]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query private var preferences: [AppPreferences]
    @Query(sort: \MagicCard.updatedAt, order: .reverse) private var magicCards: [MagicCard]

    @State private var now = Date()
    @State private var showLoginSheet = false
    @AppStorage("lumen.home.showMagicCards") private var showMagicCards = true

    private var prefs: AppPreferences? { preferences.first }

    private var isPad: Bool { horizontalSizeClass == .regular }

    private var homeColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: LumenSpacing.lg, alignment: .top),
            GridItem(.flexible(), spacing: LumenSpacing.lg, alignment: .top)
        ]
    }

    private var snapshot: LumenSnapshot {
        LumenSnapshot(
            semester: semesters.active,
            periods: periods,
            courses: courses,
            schedules: schedules,
            assignments: assignments,
            exams: exams,
            notices: notices,
            preferences: prefs
        )
    }

    private var agenda: [HomeAgendaItem] {
        ScheduleEngine.homeAgenda(snapshot, now: now)
    }

    private var pendingAssignments: [Assignment] {
        ScheduleEngine.pendingAssignments(snapshot, now: now).filter(\.showOnHome)
    }

    private var pendingExams: [Exam] {
        ScheduleEngine.pendingExams(snapshot, now: now).filter(\.showOnHome)
    }

    private var urgent: UrgentItem? {
        if agenda.contains(where: { $0.isCurrent }) { return nil }
        let soonest = agenda.map { $0.date.timeIntervalSince(now) }.min() ?? 1_000_000
        // Home only promotes a deadline when the next class is far enough away
        // for it to be the most useful thing on screen.
        guard soonest > 120 * 60 else { return nil }
        return ScheduleEngine.mostUrgent(snapshot, now: now)
    }

    private var visibleAssignments: [Assignment] { Array(pendingAssignments.prefix(2)) }
    private var visibleExams: [Exam] { Array(pendingExams.prefix(2)) }
    private var visibleNotices: [Notice] { Array(noticesToShow.prefix(2)) }
    private var noticesToShow: [Notice] {
        ScheduleEngine.upcomingNotices(snapshot, now: now).filter(\.showOnHome)
    }
    private var recentNotices: [Notice] {
        Array(notices.filter(\.showOnHome).sorted { $0.createdAt > $1.createdAt }.prefix(3))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.xl) {
                header

                if let urgent {
                    switch urgent.module {
                    case .assignment:
                        PromotedAssignmentCard(assignments: visibleAssignments, now: now)
                    case .exam:
                        PromotedExamCard(exams: visibleExams, now: now)
                    case .notice:
                        PromotedNoticeCard(notices: visibleNotices, now: now)
                    }
                }

                if showMagicCards {
                    magicCardsSection
                }

                if isPad {
                    LazyVGrid(columns: homeColumns, alignment: .leading, spacing: LumenSpacing.lg) {
                        todaySection
                        assignmentSection
                        examSection
                        noticeSection
                    }
                } else {
                    todaySection
                    assignmentSection
                    examSection
                    noticeSection
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, isPad ? 28 : LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 168)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        // The wordmark lives in the content header so it can sit tight under the
        // status bar, matching the Android header without the large-title gap.
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showLoginSheet) {
            LoginView(context: .inApp)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if signedIn { showLoginSheet = false }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { value in
            now = value
            updateWidgetSnapshot()
        }
        .onAppear {
            updateWidgetSnapshot()
        }
    }

    /// Keeps the widget / Live Activity data in sync with the most imminent
    /// deadline. Cheap: one JSON encode into the shared defaults.
    private func updateWidgetSnapshot() {
        if let assignment = pendingAssignments.first {
            WidgetSnapshotStore.write(
                CountdownSnapshot(
                    title: assignment.title,
                    subtitle: "作业 · \(assignment.effectiveCourseName)",
                    target: assignment.dueDateTime,
                    accent: "blue"
                )
            )
        } else if let exam = pendingExams.first {
            WidgetSnapshotStore.write(
                CountdownSnapshot(
                    title: exam.title,
                    subtitle: "考试 · \(exam.effectiveCourseName)",
                    target: exam.startDateTime,
                    accent: "violet"
                )
            )
        } else if let notice = ScheduleEngine.upcomingNotices(snapshot, now: now).first,
                  let deadline = notice.deadlineDateTime {
            WidgetSnapshotStore.write(
                CountdownSnapshot(
                    title: notice.title,
                    subtitle: "通知 · \(notice.urgencyLabel)",
                    target: deadline,
                    accent: "amber"
                )
            )
        } else {
            WidgetSnapshotStore.write(nil)
        }

        var items: [WidgetFeedItem] = []
        for assignment in pendingAssignments.prefix(4) {
            items.append(
                WidgetFeedItem(
                    id: "assignment-\(assignment.id)",
                    kind: "assignment",
                    title: assignment.title,
                    subtitle: "作业 · \(assignment.effectiveCourseName)",
                    target: assignment.dueDateTime,
                    accent: "blue"
                )
            )
        }
        for exam in pendingExams.prefix(4) {
            items.append(
                WidgetFeedItem(
                    id: "exam-\(exam.id)",
                    kind: "exam",
                    title: exam.title,
                    subtitle: "考试 · \(exam.effectiveCourseName)",
                    target: exam.startDateTime,
                    accent: "violet"
                )
            )
        }
        for notice in noticesToShow.prefix(4) {
            items.append(
                WidgetFeedItem(
                    id: "notice-\(notice.id)",
                    kind: "notice",
                    title: notice.title,
                    subtitle: "通知 · \(notice.urgencyLabel)",
                    target: notice.deadlineDateTime,
                    accent: "amber"
                )
            )
        }
        WidgetFeedStore.writeItems(items.sorted { ($0.target ?? .distantFuture) < ($1.target ?? .distantFuture) })
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("Lumen")
                        .font(.system(size: isPad ? 42 : 34, weight: .bold))
                        .foregroundStyle(Color.lumenInk)
                    Circle()
                        .fill(Color.lumenAccent)
                        .frame(width: 7, height: 7)
                        .offset(y: -2)
                }
                Spacer()
                HStack(spacing: LumenSpacing.sm) {
                    NavigationLink(value: Route.focusSetup) {
                        headerIcon("moon.stars")
                    }
                    .accessibilityLabel("专注模式")
                    GlobalSearchButton()
                    NavigationLink(value: Route.courseSettings) {
                        headerIcon("calendar.badge.clock")
                    }
                    .accessibilityLabel("课程设置")
                    NavigationLink(value: Route.notificationSettings) {
                        headerIcon("bell.badge")
                    }
                    .accessibilityLabel("提醒设置")

                    if auth.isSignedIn {
                        NavigationLink(value: Route.account) {
                            profileIcon
                        }
                        .accessibilityLabel("账号")
                        .accessibilityIdentifier("home.profile")
                    } else {
                        Button {
                            showLoginSheet = true
                        } label: {
                            profileIcon
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("登录")
                        .accessibilityIdentifier("home.profile")
                    }
                }
            }

            Text("\(LumenText.greeting(now: now))，\(LumenText.dateLabel(now))")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)

            HStack(spacing: LumenSpacing.sm) {
                Text(ScheduleEngine.weekLabel(snapshot, date: now))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                if let semester = semesters.active, semester.totalWeeks > 0 {
                    Text("共 \(semester.totalWeeks) 周")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
        }
    }

    private func headerIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: isPad ? 19 : 17, weight: .semibold))
            .foregroundStyle(Color.lumenAccent)
            .frame(width: isPad ? 44 : 38, height: isPad ? 44 : 38)
            .background(Circle().fill(Color.lumenSurface))
            .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
            .contentShape(Circle())
    }

    private var profileIcon: some View {
        Group {
            if let session = auth.session {
                Text(String((session.displayName ?? (session.phone.isEmpty ? "Lumen" : session.phone)).prefix(1)))
                    .font(.system(size: isPad ? 18 : 16, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: isPad ? 20 : 17, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent)
            }
        }
        .frame(width: isPad ? 44 : 38, height: isPad ? 44 : 38)
        .background(
            Circle().fill(auth.isSignedIn
                ? AnyShapeStyle(LinearGradient(
                    colors: [Color.lumenAccent, Color.lumenViolet],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                : AnyShapeStyle(Color.lumenSurface))
        )
        .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .contentShape(Circle())
    }

    // MARK: Today

    private var magicCardsSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Label("MagicCards", systemImage: "rectangle.stack.fill")
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Spacer()
                NavigationLink("全部", value: Route.magicCards)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
            }

            if magicCards.isEmpty {
                NavigationLink(value: Route.magicCards) {
                    HStack(spacing: LumenSpacing.md) {
                        Image(systemName: "rectangle.stack.badge.plus")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color.lumenViolet)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Color.lumenViolet.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("把第一个知识点做成卡片")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInk)
                            Text("支持公式、图片、PDF 与自测")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .padding(LumenSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.lumenViolet.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.lumenViolet.opacity(0.16), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: LumenSpacing.md) {
                        ForEach(magicCards.prefix(5)) { card in
                            NavigationLink(value: Route.magicCards) {
                                MagicHomeCard(card: card)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            SectionHeader(
                title: "今日日程",
                trailing: "\(LumenText.shortDate(now))",
                actionTitle: nil,
                action: nil
            )

            if agenda.isEmpty {
                LumenEmptyState(
                    title: semesters.isEmpty ? "还没设置学期与课程" : "今天没有安排",
                    message: semesters.isEmpty
                        ? "先设置学期起始周与课表，课程会按周自动出现在这里。"
                        : "添加日程，或去课程设置补充本周课表。",
                    systemImage: "calendar",
                    actionTitle: semesters.isEmpty ? "打开课程设置" : "添加日程",
                    action: nil
                )
                .lumenCard()
            } else {
                ScheduleHeroCarousel(items: agenda)
            }
        }
    }

    // MARK: Assignments

    private var assignmentSection: some View {
        ModuleCard(
            title: "作业",
            systemImage: "checkmark.seal",
            accentKey: "blue",
            count: pendingAssignments.count,
            route: .assignmentList,
            addRoute: .assignmentForm
        ) {
            if visibleAssignments.isEmpty {
                EmptyModuleRow(text: "添加作业后，会在这里显示最近截止时间。", actionTitle: "添加作业", route: .assignmentForm)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleAssignments.enumerated()), id: \.element.id) { index, assignment in
                        NavigationLink(value: Route.assignmentList) {
                            AssignmentRowView(assignment: assignment, now: now)
                        }
                        .buttonStyle(.plain)
                        if index < visibleAssignments.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
            }
        }
    }

    // MARK: Exams

    private var examSection: some View {
        ModuleCard(
            title: "考试",
            systemImage: "graduationcap",
            accentKey: "violet",
            count: pendingExams.count,
            route: .examList,
            addRoute: .examForm
        ) {
            if visibleExams.isEmpty {
                EmptyModuleRow(text: "添加考试后，会显示日期、考场与倒计时。", actionTitle: "添加考试", route: .examForm)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleExams.enumerated()), id: \.element.id) { index, exam in
                        NavigationLink(value: Route.examList) {
                            ExamRowView(exam: exam, now: now)
                        }
                        .buttonStyle(.plain)
                        if index < visibleExams.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
            }
        }
    }

    // MARK: Notices

    private var noticeSection: some View {
        ModuleCard(
            title: "通知",
            systemImage: "bell",
            accentKey: "amber",
            count: notices.filter { !$0.read }.count,
            route: .noticeList,
            addRoute: .noticeForm
        ) {
            let unread = notices.filter { !$0.read }
            if unread.isEmpty && recentNotices.isEmpty {
                EmptyModuleRow(text: "暂无通知。可以新建带截止时间的提醒。", actionTitle: "新建提醒", route: .noticeForm)
            } else {
                let items = unread.isEmpty ? recentNotices : unread
                VStack(spacing: 0) {
                    ForEach(Array(items.prefix(3).enumerated()), id: \.element.id) { index, notice in
                        NavigationLink(value: Route.noticeList) {
                            NoticeRowView(notice: notice, now: now)
                        }
                        .buttonStyle(.plain)
                        if index < min(items.count, 3) - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Module card

private struct ModuleCard<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let title: String
    let systemImage: String
    let accentKey: String
    let count: Int
    let route: Route
    let addRoute: Route
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.lumenAccentDeep(accentKey))
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.lumenAccentSoft(accentKey))
                    )
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                if count > 0 {
                    Text("\(count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.lumenSurfaceAlt))
                }
                Spacer()
                NavigationLink(value: addRoute) {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.lumenAccent)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                }
                .accessibilityLabel("添加\(title)")
                NavigationLink(value: route) {
                    Text("全部")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenAccent)
                }
                .accessibilityLabel("查看全部\(title)")
            }
            content
        }
        .lumenCard(padding: horizontalSizeClass == .regular ? 20 : LumenSpacing.lg)
    }
}

private struct EmptyModuleRow: View {
    let text: String
    let actionTitle: String
    let route: Route

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: LumenSpacing.sm)
            NavigationLink(value: route) {
                Text(actionTitle)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(Color.lumenAccentSoft))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Hero

private struct ScheduleHeroCarousel: View {
    let items: [HomeAgendaItem]
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var index = 0

    var body: some View {
        VStack(spacing: LumenSpacing.sm) {
            TabView(selection: $index) {
                ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                    Button {
                        // Jump to the Timeline tab rather than pushing a second
                        // copy of the timeline into the Home stack.
                        navigation.tab = .timeline
                    } label: {
                        ScheduleHeroCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("打开时间线")
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: horizontalSizeClass == .regular ? 220 : 188)

            if items.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<items.count, id: \.self) { dot in
                        Capsule()
                            .fill(dot == index ? Color.lumenAccent : Color.lumenHairline)
                            .frame(width: dot == index ? 16 : 6, height: 6)
                            .animation(.snappy(duration: 0.2), value: index)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct ScheduleHeroCard: View {
    let item: HomeAgendaItem
    @State private var now = Date()

    private var accent: Color {
        switch item.kind {
        case .course: return .lumenAccent
        case .schedule: return .lumenMint
        case .exam: return .lumenCoral
        }
    }

    private var target: Date {
        Calendar.current.date(bySettingHour: item.startMinute / 60, minute: item.startMinute % 60, second: 0, of: item.date) ?? item.date
    }

    private var endTarget: Date {
        Calendar.current.date(bySettingHour: item.endMinute / 60, minute: item.endMinute % 60, second: 0, of: item.date) ?? item.date
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: 6) {
                Circle()
                    .fill(item.isCurrent ? Color.lumenMint : accent)
                    .frame(width: 6, height: 6)
                Text(item.isCurrent ? "进行中" : "下一项")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(item.isCurrent ? Color.lumenMint : Color.lumenInkSecondary)
                Spacer()
                Text(item.kind.label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.lumenInkTertiary)
            }

            Text(item.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text(item.detail)
                .font(.footnote)
                .foregroundStyle(Color.lumenInkSecondary)
                .lineLimit(1)

            Spacer(minLength: 0)

            if item.isCurrent {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.kind == .course ? "距离下课" : "距离结束")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    CountdownText(
                        target: endTarget,
                        font: .system(size: 28, weight: .bold, design: .rounded),
                        tint: accent
                    )
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("距开始")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    CountdownText(
                        target: target,
                        font: .system(size: 24, weight: .semibold, design: .rounded),
                        tint: Color.lumenInk
                    )
                }
            }
            Text(item.timeLabel)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .monospacedDigit()
        }
        .padding(LumenSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accent.opacity(item.isCurrent ? 1 : 0.55))
                .frame(width: 3)
                .padding(.vertical, LumenSpacing.lg)
                .padding(.leading, 1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Promoted urgent cards

private struct PromotedAssignmentCard: View {
    let assignments: [Assignment]
    let now: Date

    var body: some View {
        if let first = assignments.first {
            PromotedCard(
                eyebrow: "最紧迫 · 作业",
                title: first.title,
                detail: first.effectiveCourseName.isEmpty ? "未分类" : first.effectiveCourseName,
                target: first.dueDateTime,
                accentKey: "blue",
                route: .assignmentList,
                now: now
            )
        }
    }
}

private struct PromotedExamCard: View {
    let exams: [Exam]
    let now: Date

    var body: some View {
        if let first = exams.first {
            PromotedCard(
                eyebrow: "最紧迫 · 考试",
                title: first.title,
                detail: [first.effectiveCourseName, first.location]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · "),
                target: first.startDateTime,
                accentKey: "violet",
                route: .examList,
                now: now
            )
        }
    }
}

private struct PromotedNoticeCard: View {
    let notices: [Notice]
    let now: Date

    var body: some View {
        if let first = notices.first, let target = first.deadlineDateTime {
            PromotedCard(
                eyebrow: "最紧迫 · 通知",
                title: first.title,
                detail: first.summary,
                target: target,
                accentKey: "amber",
                route: .noticeList,
                now: now
            )
        }
    }
}

private struct PromotedCard: View {
    let eyebrow: String
    let title: String
    let detail: String
    let target: Date
    let accentKey: String
    let route: Route
    let now: Date

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                Text(eyebrow)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccentDeep(accentKey))
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(1)
                }
                HStack(alignment: .firstTextBaseline) {
                    CountdownText(
                        target: target,
                        font: .system(size: 30, weight: .bold, design: .rounded),
                        tint: Color.lumenAccentDeep(accentKey)
                    )
                    Spacer()
                    Text(deadlineText)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .monospacedDigit()
                }
            }
            .padding(LumenSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .fill(Color.lumenAccentSoft(accentKey).opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .strokeBorder(Color.lumenAccent(accentKey).opacity(0.18), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var deadlineText: String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(target) { day = "今天" }
        else if calendar.isDateInTomorrow(target) { day = "明天" }
        else { day = LumenText.shortDate(target) }
        let minute = calendar.component(.hour, from: target) * 60 + calendar.component(.minute, from: target)
        return "\(day) \(LumenText.timeLabel(minute))"
    }
}

// MARK: - Rows

struct AssignmentRowView: View {
    let assignment: Assignment
    let now: Date
    @Environment(\.modelContext) private var context

    private var overdue: Bool { assignment.dueDateTime < now && !assignment.done }

    private var urgent: Bool {
        ScheduleEngine.isAssignmentUrgent(assignment, now: now, hours: 12) && assignment.dueDateTime >= now
    }

    var body: some View {
        HStack(alignment: .center, spacing: LumenSpacing.md) {
            Button {
                assignment.done.toggle()
                assignment.updatedAt = .now
                try? context.save()
            } label: {
                Image(systemName: assignment.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(assignment.done ? Color.lumenMint : Color.lumenInkTertiary)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(assignment.done ? "标记为未完成" : "标记为已完成")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(assignment.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(assignment.done ? Color.lumenInkTertiary : Color.lumenInk)
                        .strikethrough(assignment.done)
                        .lineLimit(2)
                    if overdue {
                        AccentPill(text: "已截止", accentKey: "coral")
                    } else if urgent {
                        AccentPill(text: "紧急", accentKey: "coral")
                    }
                }
                HStack(spacing: LumenSpacing.sm) {
                    if !assignment.effectiveCourseName.isEmpty {
                        MetaLabel(systemImage: "book.closed", text: assignment.effectiveCourseName)
                    }
                    MetaLabel(
                        systemImage: "clock",
                        text: dueText,
                        tint: overdue ? Color.lumenCoral : Color.lumenInkSecondary
                    )
                    if assignment.source == .xuexitong {
                        SourcePill(source: .xuexitong)
                    }
                }
            }

            Spacer(minLength: LumenSpacing.xs)

            TrailingCountdown(
                target: assignment.dueDateTime,
                tint: overdue || urgent ? Color.lumenCoral : Color.lumenAccent
            )
        }
        .padding(.vertical, LumenSpacing.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var dueText: String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(assignment.dueDate) { day = "今天" }
        else if calendar.isDateInTomorrow(assignment.dueDate) { day = "明天" }
        else { day = LumenText.shortDate(assignment.dueDate) }
        return "\(day) \(LumenText.timeLabel(assignment.dueMinute))"
    }
}

struct ExamRowView: View {
    let exam: Exam
    let now: Date

    private var urgent: Bool {
        ScheduleEngine.isExamUrgent(exam, now: now, hours: 36)
    }

    var body: some View {
        HStack(alignment: .center, spacing: LumenSpacing.md) {
            VStack(spacing: 2) {
                Text(dayNumber)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.lumenViolet)
                Text(monthLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            .frame(width: 44, height: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.lumenVioletSoft)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(exam.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    if urgent { AccentPill(text: "临近", accentKey: "violet") }
                }
                HStack(spacing: LumenSpacing.sm) {
                    MetaLabel(systemImage: "clock", text: LumenText.timeRange(exam.startMinute, exam.endMinute))
                    if !exam.location.isEmpty {
                        MetaLabel(systemImage: "mappin.and.ellipse", text: exam.location)
                    }
                }
                let format = ScheduleEngine.examFormatLabel(exam)
                if !format.isEmpty {
                    Text(format)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: LumenSpacing.xs)

            TrailingCountdown(
                target: exam.startDateTime,
                tint: urgent ? Color.lumenCoral : Color.lumenMint
            )
        }
        .padding(.vertical, LumenSpacing.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var dayNumber: String {
        "\(Calendar.current.component(.day, from: exam.date))"
    }

    private var monthLabel: String {
        "\(Calendar.current.component(.month, from: exam.date)) 月"
    }
}

struct NoticeRowView: View {
    let notice: Notice
    let now: Date
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(alignment: .center, spacing: LumenSpacing.md) {
            Image(systemName: notice.read ? "envelope.open" : "envelope.badge")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(notice.read ? Color.lumenInkTertiary : Color.lumenAmber)
                .frame(width: 32, height: 32)
                .background(
                    Circle().fill(notice.read ? Color.lumenSurfaceAlt : Color.lumenAmberSoft)
                )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(notice.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    UrgencyPill(level: notice.urgencyLevel)
                }
                if !notice.summary.isEmpty {
                    Text(notice.summary)
                        .font(.footnote)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
                if let deadline = notice.deadlineDateTime {
                    MetaLabel(systemImage: "hourglass", text: deadlineText(deadline))
                } else {
                    Text(LumenText.relativeTime(since: notice.createdAt, now: now))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }

            Spacer(minLength: LumenSpacing.xs)

            if let deadline = notice.deadlineDateTime {
                TrailingCountdown(target: deadline, tint: countdownTint, size: 18)
            }
        }
        .padding(.vertical, LumenSpacing.sm)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !notice.read else { return }
            notice.read = true
            try? context.save()
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(notice.read ? "" : "轻点标记为已读")
    }

    private var countdownTint: Color {
        switch min(max(notice.urgencyLevel, 1), 3) {
        case 3: return .lumenCoral
        case 2: return .lumenAmber
        default: return .lumenInkSecondary
        }
    }

    private func deadlineText(_ date: Date) -> String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(date) { day = "今天" }
        else if calendar.isDateInTomorrow(date) { day = "明天" }
        else { day = LumenText.shortDate(date) }
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        return "\(day) \(LumenText.timeLabel(minute))"
    }
}

private struct MagicHomeCard: View {
    let card: MagicCard

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            MagicCardBackground(card: card)
            LinearGradient(
                colors: [.clear, .black.opacity(0.62)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                        .font(.caption.weight(.semibold))
                    Spacer()
                    MasteryDots(value: card.mastery, target: card.quizTargetCount)
                }
                .foregroundStyle(.white.opacity(0.82))

                Text(card.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !card.courseName.isEmpty {
                    Text(card.courseName)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }
            .padding(12)
        }
        .frame(width: 176, height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.13), lineWidth: 0.5)
        )
    }
}
