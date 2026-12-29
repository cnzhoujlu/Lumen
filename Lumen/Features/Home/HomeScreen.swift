import Foundation
import SwiftUI
import SwiftData
import Combine

struct HomeScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AuthStore.self) private var auth
    @Environment(ToastCenter.self) private var toast
    @Query private var semesters: [Semester]
    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Query(sort: \Course.name) private var courses: [Course]
    @Query private var schedules: [ScheduleItem]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query(sort: \Trip.startDate) private var trips: [Trip]
    @Query(sort: \TripEvent.startDate) private var tripEvents: [TripEvent]
    @Query(sort: \Vacation.startDate) private var vacations: [Vacation]
    @Query private var preferences: [AppPreferences]
    @Query(sort: \MagicCard.updatedAt, order: .reverse) private var magicCards: [MagicCard]
    @Query(sort: \VocabDeck.createdAt) private var vocabDecks: [VocabDeck]

    @State private var now = Date()
    @State private var showLoginSheet = false
    @AppStorage("lumen.home.showMagicCards") private var showMagicCards = true

    private var prefs: AppPreferences? { preferences.first }
    private var assignmentLayout: EntryLayoutStyle { prefs?.assignmentLayout ?? .vertical }
    private var examLayout: EntryLayoutStyle { prefs?.examLayout ?? .vertical }

    private var activeVacation: Vacation? {
        vacations.first { $0.isActive(now: now) }
    }

    /// During a vacation the exam card disappears unless the vacation itself
    /// has an exam. Existing exams outside the holiday window do not bring the
    /// card back.
    private var showsExamSection: Bool {
        guard let activeVacation, (prefs?.vacationHideExamCard ?? true) else { return true }
        return exams.contains {
            !$0.done && $0.showOnHome && $0.startDateTime >= now && activeVacation.containsDay($0.date)
        }
    }

    private var urgentSnapshot: LumenSnapshot {
        var value = snapshot
        if !showsExamSection { value.exams = [] }
        return value
    }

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
            tripEvents: (prefs?.tripShowOnHome ?? true) ? tripEvents : [],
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
        return ScheduleEngine.mostUrgent(urgentSnapshot, now: now)
    }

    private var visibleAssignments: [Assignment] { Array(pendingAssignments.prefix(2)) }
    private var visibleExams: [Exam] { Array(pendingExams.prefix(2)) }
    private var relevantVacations: [Vacation] {
        vacations.filter { $0.isEnabled && $0.endDateTime >= now }
    }
    private var visibleTrips: [Trip] {
        Array(
            trips.filter { $0.status(now: now) != .completed }
                .sorted { lhs, rhs in
                    let lhsHoliday = overlapsVacation(lhs)
                    let rhsHoliday = overlapsVacation(rhs)
                    if lhsHoliday != rhsHoliday { return lhsHoliday }
                    let lhsActive = lhs.status(now: now) == .active
                    let rhsActive = rhs.status(now: now) == .active
                    if lhsActive != rhsActive { return lhsActive }
                    return lhs.startDate < rhs.startDate
                }
                .prefix(2)
        )
    }
    private var returningTrips: [Trip] {
        trips.filter {
            $0.status(now: now) == .active
                && Calendar.current.isDate($0.endDate, inSameDayAs: now)
        }
    }
    private var vacationResumption: VacationResumptionSummary? {
        guard let activeVacation else { return nil }
        let remaining = activeVacation.endDateTime.timeIntervalSince(now)
        guard remaining > 0, remaining <= 86_400 else { return nil }
        return VacationResumptionSummary(
            vacation: activeVacation,
            assignments: assignments,
            exams: exams
        )
    }
    private func overlapsVacation(_ trip: Trip) -> Bool {
        relevantVacations.contains {
            $0.overlaps(startDate: trip.startDate, endDate: trip.endDate)
        }
    }
    private var upcomingTripEvents: [TripEvent] {
        tripEvents
            .filter { $0.startDateTime >= now }
            .sorted { $0.startDateTime < $1.startDateTime }
    }
    private var visibleNotices: [Notice] { Array(noticesToShow.prefix(2)) }
    private var noticesToShow: [Notice] {
        ScheduleEngine.upcomingNotices(snapshot, now: now).filter(\.showOnHome)
    }
    private var recentNotices: [Notice] {
        Array(notices.filter(\.showOnHome).sorted { $0.createdAt > $1.createdAt }.prefix(3))
    }

    private var vocabSummary: String {
        guard !vocabDecks.isEmpty else { return "开始背第一组单词" }
        let wordCount = vocabDecks.reduce(0) { $0 + $1.words.count }
        return "\(vocabDecks.count) 个题库 · \(wordCount) 词"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.xl) {
                header
                if let activeVacation, (prefs?.vacationShowOnHome ?? true), (prefs?.vacationShowCountdown ?? true) {
                    VacationCountdownCard(
                        vacation: activeVacation,
                        onClose: { hideVacationCountdown() },
                        resumption: vacationResumption
                    )
                }
                if (prefs?.tripShowOnHome ?? true), !returningTrips.isEmpty {
                    TripGatedLink(destination: Route.tripDetail(returningTrips[0].id)) {
                        returnBufferCard
                    }
                    .buttonStyle(LumenPressStyle())
                }
                quickAccessSection

                if let urgent {
                    switch urgent.module {
                    case .assignment:
                        PromotedAssignmentCard(assignments: visibleAssignments, now: now)
                    case .exam:
                        PromotedExamCard(exams: visibleExams, now: now)
                    case .notice:
                        PromotedNoticeCard(notices: visibleNotices, now: now)
                    case .tripEvent:
                        if prefs?.tripShowOnHome ?? true {
                            PromotedTripEventCard(events: Array(upcomingTripEvents.prefix(2)), now: now)
                        }
                    }
                }

                if isPad {
                    LazyVGrid(columns: homeColumns, alignment: .leading, spacing: LumenSpacing.lg) {
                        todaySection
                        assignmentSection
                        if showsExamSection {
                            examSection
                        }
                        if (prefs?.tripShowOnHome ?? true), !visibleTrips.isEmpty {
                            tripSection
                        }
                        noticeSection
                    }
                } else {
                    todaySection
                    assignmentSection
                    if showsExamSection {
                        examSection
                    }
                    if (prefs?.tripShowOnHome ?? true), !visibleTrips.isEmpty {
                        tripSection
                    }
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
        .lumenAnimate(showMagicCards)
        .lumenAnimate(assignmentLayout)
        .lumenAnimate(examLayout)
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

    private func hideVacationCountdown() {
        guard let prefs else { return }
        prefs.vacationShowCountdown = false
        try? context.save()
        toast.show("已关闭假期倒计时，可在假期模式设置中重新开启")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("Lumen")
                        .lumenScreenTitle(prominent: isPad)
                    Circle()
                        .fill(Color.lumenAccent)
                        .frame(width: 7, height: 7)
                        .offset(y: -2)
                        .accessibilityHidden(true)
                }
                Spacer()
                HStack(spacing: 4) {
                    NavigationLink(value: Route.focusSetup) {
                        headerIcon("moon.stars")
                    }
                    .buttonStyle(LumenPressStyle())
                    .accessibilityLabel("专注模式")
                    GlobalSearchButton()
                    NavigationLink(value: Route.courseSettings) {
                        headerIcon("calendar.badge.clock")
                    }
                    .buttonStyle(LumenPressStyle())
                    .accessibilityLabel("课程设置")
                    NavigationLink(value: Route.notificationSettings) {
                        headerIcon("bell.badge")
                    }
                    .buttonStyle(LumenPressStyle())
                    .accessibilityLabel("提醒设置")

                    if auth.isSignedIn {
                        NavigationLink(value: Route.account) {
                            profileIcon
                        }
                        .buttonStyle(LumenPressStyle())
                        .accessibilityLabel("账号")
                        .accessibilityIdentifier("home.profile")
                    } else {
                        Button {
                            showLoginSheet = true
                        } label: {
                            profileIcon
                        }
                        .buttonStyle(LumenPressStyle())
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
        LumenIconButtonLabel(systemName: systemName, pointSize: isPad ? 18 : 16)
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
        .frame(width: 40, height: 40)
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

    @ViewBuilder
    private var quickAccessSection: some View {
        Group {
            if showMagicCards {
                HStack(spacing: LumenSpacing.md) {
                    magicQuickCard
                    vocabQuickCard
                }
                .transition(.opacity)
            } else {
                vocabQuickCard
                    .transition(.opacity)
            }
        }
    }

    private var magicQuickCard: some View {
        HomeQuickCard(
            title: "闪卡",
            detail: magicCards.isEmpty ? "把第一个知识点做成卡片" : "\(magicCards.count) 张卡片",
            symbol: "rectangle.stack.fill",
            colors: [Color.lumenViolet, Color.lumenAccent],
            route: .magicCards
        )
    }

    private var vocabQuickCard: some View {
        HomeQuickCard(
            title: "LumenVocab",
            detail: vocabSummary,
            symbol: "character.book.closed.fill",
            colors: [Color.lumenAmber, Color.lumenCoral],
            route: .vocabHome
        )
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
            } else if assignmentLayout == .horizontal {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: LumenSpacing.md) {
                        ForEach(visibleAssignments) { assignment in
                            NavigationLink(value: Route.assignmentList) {
                                AssignmentMiniCard(assignment: assignment, now: now)
                            }
                            .buttonStyle(LumenPressStyle())
                        }
                    }
                }
                .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleAssignments.enumerated()), id: \.element.id) { index, assignment in
                        NavigationLink(value: Route.assignmentList) {
                            AssignmentRowView(assignment: assignment, now: now)
                        }
                        .buttonStyle(LumenPressStyle())
                        if index < visibleAssignments.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .transition(.opacity)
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
            } else if examLayout == .horizontal {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: LumenSpacing.md) {
                        ForEach(visibleExams) { exam in
                            NavigationLink(value: Route.examList) {
                                ExamMiniCard(exam: exam, now: now)
                            }
                            .buttonStyle(LumenPressStyle())
                        }
                    }
                }
                .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleExams.enumerated()), id: \.element.id) { index, exam in
                        NavigationLink(value: Route.examList) {
                            ExamRowView(exam: exam, now: now)
                        }
                        .buttonStyle(LumenPressStyle())
                        if index < visibleExams.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: Trips

    private var returnBufferCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "airplane.arrival")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.lumenAmber)
                Text("返程日 · 恢复缓冲")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            Text("今天返程：\(returningTrips.map { $0.title.isEmpty ? "未命名旅程" : $0.title }.joined(separator: "、"))。建议留出整理、休息和恢复学习节奏的时间，不要把返程日排满。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(LumenSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenAmber.opacity(0.32), lineWidth: 0.8)
        )
    }

    private var tripSection: some View {
        ModuleCard(
            title: "旅程",
            systemImage: "airplane.departure",
            accentKey: "coral",
            count: trips.filter { $0.status(now: now) != .completed }.count,
            route: .tripList,
            addRoute: .tripForm,
            premiumFeature: .trips
        ) {
            if visibleTrips.isEmpty {
                EmptyModuleRow(
                    text: "添加旅程后，会在这里显示出发倒计时与行程进度。",
                    actionTitle: "添加旅程",
                    route: .tripForm,
                    premiumFeature: .trips
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleTrips.enumerated()), id: \.element.id) { index, trip in
                        TripGatedLink(destination: Route.tripDetail(trip.id)) {
                            TripHomeRow(
                                trip: trip,
                                now: now,
                                overlapsVacation: overlapsVacation(trip)
                            )
                        }
                        .buttonStyle(LumenPressStyle())
                        if index < visibleTrips.count - 1 {
                            LumenHairline(leading: 76)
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
                        .buttonStyle(LumenPressStyle())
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
    var premiumFeature: LumenPremiumFeature? = nil
    @ViewBuilder var content: Content
    @EnvironmentObject private var entitlements: EntitlementStore

    private var locked: Bool {
        guard let premiumFeature else { return false }
        return !entitlements.canUse(premiumFeature)
    }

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
                moduleAction(route: addRoute) {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.lumenAccent)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                }
                .accessibilityLabel("添加\(title)")
                moduleAction(route: route) {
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

    @ViewBuilder
    private func moduleAction<Label: View>(route: Route, @ViewBuilder label: () -> Label) -> some View {
        if locked, let premiumFeature {
            Button {
                LumenHaptic.light()
                PaywallCenter.shared.present(premiumFeature)
            } label: {
                label()
            }
        } else {
            NavigationLink(value: route, label: label)
        }
    }
}

private struct EmptyModuleRow: View {
    let text: String
    let actionTitle: String
    let route: Route
    var premiumFeature: LumenPremiumFeature? = nil
    @EnvironmentObject private var entitlements: EntitlementStore

    private var locked: Bool {
        guard let premiumFeature else { return false }
        return !entitlements.canUse(premiumFeature)
    }

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: LumenSpacing.sm)
            Group {
                if locked, let premiumFeature {
                    Button {
                        LumenHaptic.light()
                        PaywallCenter.shared.present(premiumFeature)
                    } label: {
                        actionLabel
                    }
                } else {
                    NavigationLink(value: route) {
                        actionLabel
                    }
                }
            }
            .buttonStyle(LumenPressStyle())
        }
    }

    private var actionLabel: some View {
        Text(actionTitle)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.lumenAccent)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(Capsule().fill(Color.lumenAccentSoft))
    }
}

// MARK: - Hero

private struct ScheduleHeroCarousel: View {
    let items: [HomeAgendaItem]
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    var body: some View {
        VStack(spacing: LumenSpacing.sm) {
            TabView(selection: $index) {
                ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                    Button {
                        // Jump to the Timeline tab rather than pushing a second
                        // copy of the timeline into the Home stack.
                        LumenHaptic.light()
                        navigation.tab = .timeline
                    } label: {
                        ScheduleHeroCard(item: item)
                    }
                    .buttonStyle(LumenPressStyle())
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
                            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: index)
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
        case .trip: return .lumenViolet
        }
    }

    private var target: Date {
        let day = Calendar.current.startOfDay(for: item.date)
        return Calendar.current.date(byAdding: .minute, value: item.startMinute, to: day) ?? item.date
    }

    private var endTarget: Date {
        let day = Calendar.current.startOfDay(for: item.date)
        return Calendar.current.date(byAdding: .minute, value: item.endMinute, to: day) ?? item.date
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
        .lumenSurface()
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

private struct PromotedTripEventCard: View {
    let events: [TripEvent]
    let now: Date

    var body: some View {
        if let first = events.first {
            let title = first.title.isEmpty ? first.kindInfo.title : first.title
            let detail = [first.kindInfo.title, first.place.name]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            PromotedCard(
                eyebrow: "最紧迫 · 旅程",
                title: title,
                detail: detail,
                target: first.startDateTime,
                accentKey: first.kindInfo.accentKey,
                route: first.trip.map { Route.tripDetail($0.id) } ?? Route.tripList,
                now: now,
                premiumFeature: .trips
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
    var premiumFeature: LumenPremiumFeature? = nil
    @EnvironmentObject private var entitlements: EntitlementStore

    private var locked: Bool {
        guard let premiumFeature else { return false }
        return !entitlements.canUse(premiumFeature)
    }

    var body: some View {
        Group {
            if locked, let premiumFeature {
                Button {
                    LumenHaptic.light()
                    PaywallCenter.shared.present(premiumFeature)
                } label: {
                    cardContent
                }
            } else {
                NavigationLink(value: route) {
                    cardContent
                }
            }
        }
        .buttonStyle(LumenPressStyle())
        .accessibilityElement(children: .combine)
    }

    private var cardContent: some View {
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
        .shadow(color: Color.lumenAccent(accentKey).opacity(0.10), radius: 12, y: 6)
    }

    private var deadlineText: String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(target) { day = "今天" }
        else if calendar.isDateInTomorrow(target) { day = "明天" }
        else { day = LumenText.shortDate(target) }
        let minute = calendar.component(.hour, from: target) * 60 + calendar.component(.minute, from: target)
        return "\(day) \(LumenText.timeLabel(minute, clock24h: clock24h))"
    }

    @Environment(\.lumenClock24h) private var clock24h
}

// MARK: - Rows

struct AssignmentRowView: View {
    let assignment: Assignment
    let now: Date
    @Environment(\.modelContext) private var context
    @Environment(\.lumenClock24h) private var clock24h
    @Environment(\.lumenAssignmentUrgentHours) private var urgentHours
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var overdue: Bool { assignment.dueDateTime < now && !assignment.done }

    private var urgent: Bool {
        ScheduleEngine.isAssignmentUrgent(assignment, now: now, hours: urgentHours) && assignment.dueDateTime >= now
    }

    var body: some View {
        HStack(alignment: .center, spacing: LumenSpacing.md) {
            Button {
                LumenHaptic.selection()
                withAnimation(.lumenSettle(reduceMotion: reduceMotion)) {
                    assignment.done.toggle()
                    assignment.updatedAt = .now
                }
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
                    if assignment.vacationID != nil {
                        AccentPill(text: "假期结束", accentKey: "amber")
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
        return "\(day) \(LumenText.timeLabel(assignment.dueMinute, clock24h: clock24h))"
    }
}

struct ExamRowView: View {
    let exam: Exam
    let now: Date
    @Environment(\.lumenClock24h) private var clock24h
    @Environment(\.lumenExamUrgentHours) private var urgentHours

    private var urgent: Bool {
        ScheduleEngine.isExamUrgent(exam, now: now, hours: urgentHours)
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
                    MetaLabel(systemImage: "clock", text: LumenText.timeRange(exam.startMinute, exam.endMinute, clock24h: clock24h))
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
    @Environment(\.lumenClock24h) private var clock24h
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            withAnimation(.lumenSettle(reduceMotion: reduceMotion)) {
                notice.read = true
            }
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
        return "\(day) \(LumenText.timeLabel(minute, clock24h: clock24h))"
    }
}

private struct AssignmentMiniCard: View {
    let assignment: Assignment
    let now: Date
    @Environment(\.lumenClock24h) private var clock24h
    @Environment(\.lumenAssignmentUrgentHours) private var urgentHours

    private var overdue: Bool { assignment.dueDateTime < now && !assignment.done }
    private var urgent: Bool {
        ScheduleEngine.isAssignmentUrgent(assignment, now: now, hours: urgentHours) && assignment.dueDateTime >= now
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text(assignment.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
            if !assignment.effectiveCourseName.isEmpty {
                Text(assignment.effectiveCourseName)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            TrailingCountdown(
                target: assignment.dueDateTime,
                tint: overdue || urgent ? Color.lumenCoral : Color.lumenAccent,
                size: 18
            )
            Text(LumenText.timeLabel(assignment.dueMinute, clock24h: clock24h))
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .monospacedDigit()
        }
        .padding(LumenSpacing.md)
        .frame(width: 168, height: 132, alignment: .leading)
        .lumenSurface()
    }
}

private struct ExamMiniCard: View {
    let exam: Exam
    let now: Date
    @Environment(\.lumenClock24h) private var clock24h
    @Environment(\.lumenExamUrgentHours) private var urgentHours

    private var urgent: Bool {
        ScheduleEngine.isExamUrgent(exam, now: now, hours: urgentHours)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text(exam.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
            Text(LumenText.timeRange(exam.startMinute, exam.endMinute, clock24h: clock24h))
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            Spacer(minLength: 0)
            TrailingCountdown(
                target: exam.startDateTime,
                tint: urgent ? Color.lumenCoral : Color.lumenMint,
                size: 18
            )
        }
        .padding(LumenSpacing.md)
        .frame(width: 168, height: 132, alignment: .leading)
        .lumenSurface()
    }
}

private struct HomeQuickCard: View {
    let title: String
    let detail: String
    let symbol: String
    let colors: [Color]
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: LumenSpacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(
                                colors: colors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(1)
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .lumenSurface()
            .contentShape(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous))
        }
        .buttonStyle(LumenPressStyle())
        .accessibilityElement(children: .combine)
    }
}
