import Foundation
import SwiftUI
import SwiftData
import UserNotifications
import PhotosUI
import UIKit

struct SettingsScreen: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var preferences: [AppPreferences]
    @Query private var semesters: [Semester]
    @Query private var courses: [Course]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var mistakes: [Mistake]
    @Query private var resources: [StudyResource]

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                Text("设置")
                    .lumenScreenTitle(prominent: horizontalSizeClass == .regular)
                Spacer()
                GlobalSearchButton()
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, LumenSpacing.sm)

            Group {
                if let prefs = preferences.first {
                    SettingsForm(
                        prefs: prefs,
                        semester: semesters.active,
                        counts: SettingsCounts(
                            courses: courses.count,
                            assignments: assignments.count,
                            exams: exams.count,
                            mistakes: mistakes.count,
                            resources: resources.count
                        )
                    )
                    .frame(maxWidth: 900)
                    .frame(maxWidth: .infinity)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(LumenBackground())
                }
            }
        }
        .background(LumenBackground())
        // Same treatment as Home and Timeline: no large-title dead space.
        .toolbar(.hidden, for: .navigationBar)
        // Keep the last section of the Form clear of the floating quick-add.
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 120) }
    }
}

struct SettingsCounts {
    let courses: Int
    let assignments: Int
    let exams: Int
    let mistakes: Int
    let resources: Int
}

private struct SettingsForm: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(AuthStore.self) private var auth
    @EnvironmentObject private var entitlements: EntitlementStore

    @Bindable var prefs: AppPreferences
    let semester: Semester?
    let counts: SettingsCounts

    @State private var showClearConfirm = false
    @State private var backgroundPicker: PhotosPickerItem?
    @State private var showDeveloperPrompt = false
    @State private var developerPassword = ""
    @State private var showDeveloperPreview = false
    @State private var showToolOrder = false
    @StateObject private var toolOrder = ToolOrderStore.shared

    @AppStorage("lumen.entrySortKey") private var sortKeyRaw = "deadline"
    @AppStorage("lumen.entrySortAscending") private var sortAscending = true
    @AppStorage("lumen.home.showMagicCards") private var showMagicCards = true
    @Query private var vacations: [Vacation]
    @Query(sort: \Trip.startDate) private var trips: [Trip]

    private var vacationLinkValue: String {
        if let active = vacations.first(where: { $0.isActive() }) {
            return active.name
        }
        if let upcoming = vacations
            .filter({ $0.isEnabled && $0.startDateTime > Date() })
            .sorted(by: { $0.startDate < $1.startDate })
            .first {
            return upcoming.name
        }
        return vacations.isEmpty ? "未设置" : "\(vacations.count) 个"
    }

    private var tripLinkValue: String {
        if trips.isEmpty { return "未创建" }
        let active = trips.filter { $0.status() == .active }.count
        if active > 0 { return "\(active) 段进行中" }
        return "\(trips.count) 段"
    }

    var body: some View {
        Form {
            Section {
                Button {
                    PaywallCenter.shared.present(.accountUpgrade)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: entitlements.isUnlimited ? "crown.fill" : "sparkles")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(entitlements.isUnlimited ? Color.lumenAmber : Color.lumenAccent)
                            .frame(width: 36, height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(entitlements.isUnlimited ? Color.lumenAmberSoft : Color.lumenAccentSoft)
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lumen Unlimited")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInk)
                            Text(entitlements.badgeDetail)
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer()
                        Text(entitlements.badgeTitle)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(entitlements.isUnlimited ? Color.lumenAmber : Color.lumenAccent)
                    }
                }
                .buttonStyle(.plain)
            } header: {
                Text("订阅")
            }

            Section {
                NavigationLink(value: Route.courseSettings) {
                    LabeledContent("课程设置", value: "\(counts.courses) 门课程")
                }
                NavigationLink(value: Route.notificationSettings) {
                    LabeledContent("提醒设置", value: prefs.notificationsEnabled ? "已开启" : "已关闭")
                }
                NavigationLink(value: Route.watchSettings) {
                    LabeledContent("Apple Watch", value: PhoneWatchSession.shared.isWatchAppInstalled ? "已连接" : "同步日常安排")
                }
                Button {
                    showToolOrder = true
                } label: {
                    LabeledContent("工具箱卡片顺序", value: "自定义")
                }
            } header: {
                Text("学习")
            }

            Section {
                NavigationLink(value: Route.vacationSettings) {
                    LabeledContent("假期模式设置", value: vacationLinkValue)
                }
                Toggle("主页显示假期卡片", isOn: $prefs.vacationShowOnHome)
            } header: {
                Text("假期模式")
            } footer: {
                Text("假期模式免费可用。到达起止时间后会自动进入假期模式。隐藏考试卡片、倒计时和假期作业工具仍在「假期模式设置」中调整。")
            }

            Section {
                TripGatedLink(destination: Route.tripList) {
                    LabeledContent("旅程列表", value: tripLinkValue)
                }
                Toggle("主页显示旅程", isOn: $prefs.tripShowOnHome)
                Toggle("时间线显示旅程日程", isOn: $prefs.tripShowOnTimeline)
                Toggle("规划页显示相邻事件路程", isOn: $prefs.tripShowTravelGaps)
                Picker("地点搜索默认范围", selection: $prefs.tripDefaultSearchRadiusMeters) {
                    Text("附近 5 公里").tag(5_000.0)
                    Text("附近 10 公里").tag(10_000.0)
                    Text("附近 25 公里").tag(25_000.0)
                    Text("附近 50 公里").tag(50_000.0)
                }
            } header: {
                Text("旅程")
            } footer: {
                Text("旅程规划属于 Lumen Unlimited。关闭主页或时间线显示不会删除已有旅程。规划页会优先使用地图返回的路程和步行/驾车时间，无法取得路线时只显示直线距离。")
            }

            Section {
                Toggle("主页显示闪卡", isOn: $showMagicCards)
            } header: {
                Text("主页组件")
            } footer: {
                Text("关闭后，主页上的闪卡卡片区域会隐藏；你仍然可以从 Studybuddy 进入闪卡。")
            }

            LiveActivitySettingsSection()

            Section {
                Toggle("24 小时制", isOn: $prefs.clock24h)
                Picker("默认时间线视图", selection: $prefs.defaultTimelineModeRaw) {
                    Text("三日").tag(TimelineMode.threeDay.rawValue)
                    Text("单日").tag(TimelineMode.day.rawValue)
                }
                .pickerStyle(.menu)
                Toggle("显示已完成的作业", isOn: $prefs.showCompletedAssignments)
                Picker("深色模式", selection: $prefs.appearanceRaw) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.label).tag(appearance.rawValue)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("显示")
            }

            Section {
                Picker("界面语言", selection: $prefs.languageCode) {
                    Text("跟随系统").tag("system")
                    Text("简体中文").tag("zh-Hans")
                    Text("繁體中文").tag("zh-Hant")
                    Text("English").tag("en")
                    Text("Français").tag("fr")
                }
                .pickerStyle(.menu)
            } header: {
                Text("语言与地区")
            } footer: {
                Text("切换后立即生效；个别尚未翻译的文案会回退为中文。")
            }

            Section {
                let name = prefs.timelineBackgroundImage
                if !name.isEmpty,
                   let image = UIImage(contentsOfFile: LumenFiles.backgroundURL(name).path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 120)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button(role: .destructive) {
                        LumenFiles.deleteBackgroundImage(named: name)
                        prefs.timelineBackgroundImage = ""
                    } label: {
                        Label("移除背景图片", systemImage: "trash")
                    }
                }

                PhotosPicker(selection: $backgroundPicker, matching: .images) {
                    Label("选择时间线背景图片", systemImage: "photo")
                }
                .onChange(of: backgroundPicker) { _, item in
                    loadBackground(item)
                }

                if !prefs.timelineBackgroundImage.isEmpty {
                    Slider(value: $prefs.timelineBackgroundOpacity, in: 0.05...0.8) {
                        Text("不透明度")
                    }
                    .tint(Color.lumenAccent)
                    .transition(.opacity)
                    LabeledContent("不透明度", value: "\(Int(prefs.timelineBackgroundOpacity * 100))%")
                        .transition(.opacity)
                }
            } header: {
                Text("时间线背景")
            } footer: {
                Text("图片保存在应用内；不透明度越低，课表格子越清晰。")
            }

            Section {
                Picker("排序方式", selection: $sortKeyRaw) {
                    Text("按截止时间").tag("deadline")
                    Text("按课程").tag("course")
                }
                Toggle("正序", isOn: $sortAscending)
            } header: {
                Text("列表默认排序")
            } footer: {
                Text("作用于作业、考试与通知的全部列表，可随时在列表右上角切换。")
            }

            Section {
                Toggle("长倒计时显示秒", isOn: $prefs.showSecondsForLongCountdowns)
                Toggle("中文倒计时单位", isOn: $prefs.useChineseCountdownUnits)
                Picker("作业布局", selection: $prefs.assignmentLayoutRaw) {
                    ForEach(EntryLayoutStyle.allCases) { style in
                        Text(style.label).tag(style.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Picker("考试布局", selection: $prefs.examLayoutRaw) {
                    ForEach(EntryLayoutStyle.allCases) { style in
                        Text(style.label).tag(style.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("倒计时与布局")
            } footer: {
                Text("不足一天时按分秒显示；超过一天时使用“天 / 时 / 分”。")
            }

            Section {
                Stepper(value: $prefs.assignmentUrgentHours, in: 1...72) {
                    LabeledContent("作业紧急阈值", value: "\(prefs.assignmentUrgentHours) 小时")
                }
                Stepper(value: $prefs.examUrgentHours, in: 1...240) {
                    LabeledContent("考试紧急阈值", value: "\(prefs.examUrgentHours) 小时")
                }
            } header: {
                Text("紧急提醒")
            } footer: {
                Text("进入阈值后，主页会用强调色标出剩余时间。")
            }

            Section {
                LabeledContent("学期", value: semester.map { "\($0.totalWeeks) 周" } ?? "未设置")
                LabeledContent("作业 / 考试", value: "\(counts.assignments) / \(counts.exams)")
                LabeledContent("错题 / 资料", value: "\(counts.mistakes) / \(counts.resources)")
            } header: {
                Text("数据概览")
            }

            Section {
                if entitlements.isUnlimited {
                    Toggle("允许 GPA 云同步", isOn: $prefs.gpaSyncEnabled)
                    Toggle("允许账本云同步", isOn: $prefs.ledgerSyncEnabled)
                    Toggle("允许 Cinelife 云同步", isOn: $prefs.cineSyncEnabled)
                } else {
                    lockedSyncRow("GPA 云同步")
                    lockedSyncRow("账本云同步")
                    lockedSyncRow("Cinelife 云同步")
                }
            } header: {
                Text("学习工具云同步")
            } footer: {
                if entitlements.isUnlimited {
                    Text("默认关闭，GPA、账本与 Cinelife 只保存在本机。开启后会在下一次同步时上传；关闭不会自动删除历史云端副本，可在「云端数据管理」中删除。Cinelife 海报与这个开关本身不会同步。")
                } else {
                    Text("云同步是 Lumen Unlimited 功能。免费版数据仍会自动保存在本机，不卸载就不会丢失。")
                }
            }

            Section {
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Text("清空本地学习数据")
                }
            } footer: {
                Text("学期、课程、作业、考试、通知、错题、资料、GPA、账本与专注记录都会被删除，且无法恢复。")
            }

            Section {
                NavigationLink(value: Route.privacySettings) {
                    Label("隐私设置", systemImage: "hand.raised")
                }
                NavigationLink(value: Route.readingSettings) {
                    Label("阅读设置", systemImage: "book")
                }
            } header: {
                Text("隐私与阅读")
            }

            Section {
                NavigationLink(value: Route.accountSecurity) {
                    Label("账号与安全", systemImage: "lock.shield")
                }
                NavigationLink(value: Route.cloudData) {
                    Label("云端数据管理", systemImage: "externaldrive.badge.icloud")
                }
            } header: {
                Text("账号与安全")
            }

            Section {
                NavigationLink(value: Route.aboutLumen) {
                    Label("关于 Lumen", systemImage: "info.circle")
                }
                NavigationLink(value: Route.sdkList) {
                    Label("第三方 SDK 清单", systemImage: "shippingbox")
                }
                NavigationLink(value: Route.privacyPolicy) {
                    Label("隐私政策", systemImage: "hand.raised")
                }
                NavigationLink(value: Route.userAgreement) {
                    Label("用户协议", systemImage: "doc.text")
                }
            } header: {
                Text("法律与关于")
            }

            Section {
                Button {
                    showDeveloperPrompt = true
                } label: {
                    Text("开发者预览")
                }
                .navigationDestination(isPresented: $showDeveloperPreview) {
                    DeveloperPreviewView()
                }
                LabeledContent("版本", value: "1.0 (1)")
            } header: {
                Text("关于")
            }
        }
        .sheet(isPresented: $showToolOrder) {
            ToolOrderEditor(store: toolOrder)
                .presentationDetents([.medium, .large])
        }
        .alert("开发者验证", isPresented: $showDeveloperPrompt) {
            SecureField("口令", text: $developerPassword)
            Button("进入") {
                let password = developerPassword
                developerPassword = ""
                if password == "080119" {
                    UserDefaults.standard.set(true, forKey: "lumen.dev.localUnlocked")
                    showDeveloperPreview = true
                } else {
                    toast.show("开发者口令错误")
                }
            }
            Button("取消", role: .cancel) {
                developerPassword = ""
            }
        } message: {
            Text("开发者口令仅在本机验证，不会连接服务器。")
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .confirmationDialog("清空本地学习数据？", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("清空数据", role: .destructive) {
                do {
                    try LumenSeeder.clearStudyData(context)
                    toast.show("本地学习数据已清空")
                } catch {
                    toast.show("清空失败，请稍后重试")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作会删除全部学期、课程与记录，无法撤销。")
        }
        .onAppear {
            if sortKeyRaw != prefs.entrySortKeyRaw {
                sortKeyRaw = prefs.entrySortKeyRaw
            }
            if sortAscending != prefs.entrySortAscending {
                sortAscending = prefs.entrySortAscending
            }
        }
        .onChange(of: sortKeyRaw) { _, value in
            prefs.entrySortKeyRaw = value
            persistPrefs()
        }
        .onChange(of: sortAscending) { _, value in
            prefs.entrySortAscending = value
            persistPrefs()
        }
        .onChange(of: prefsStamp) { _, _ in
            persistPrefs()
        }
        .onDisappear {
            persistPrefs()
        }
        .lumenAnimate(prefs.notificationsEnabled)
        .lumenAnimate(prefs.timelineBackgroundImage)
        .lumenAnimate(entitlements.isUnlimited)
    }

    /// Compact stamp so any preference mutation is written immediately. TabView
    /// keeps Settings alive, so `onDisappear` alone would leave Home reading
    /// stale in-memory values after a relaunch.
    private var prefsStamp: String {
        [
            prefs.clock24h.description,
            prefs.defaultTimelineModeRaw,
            prefs.showCompletedAssignments.description,
            prefs.appearanceRaw,
            prefs.languageCode,
            prefs.timelineBackgroundImage,
            String(prefs.timelineBackgroundOpacity),
            prefs.showSecondsForLongCountdowns.description,
            prefs.useChineseCountdownUnits.description,
            prefs.assignmentLayoutRaw,
            prefs.examLayoutRaw,
            String(prefs.assignmentUrgentHours),
            String(prefs.examUrgentHours),
            prefs.gpaSyncEnabled.description,
            prefs.ledgerSyncEnabled.description,
            prefs.cineSyncEnabled.description,
            prefs.vacationShowOnHome.description,
            prefs.tripShowOnHome.description,
            prefs.tripShowOnTimeline.description,
            prefs.tripShowTravelGaps.description,
            String(prefs.tripDefaultSearchRadiusMeters)
        ].joined(separator: "|")
    }

    private func persistPrefs() {
        prefs.updatedAt = .now
        try? context.save()
        PhoneWatchSession.shared.publishSnapshot()
    }

    private func lockedSyncRow(_ title: String) -> some View {
        Button {
            PaywallCenter.shared.present(.cloudSync)
        } label: {
            HStack {
                Label(title, systemImage: "lock.fill")
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer()
                Text("Lumen Unlimited")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
            }
        }
        .buttonStyle(.plain)
    }

    private func loadBackground(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let name = LumenFiles.saveBackgroundImage(image) else { return }
            let old = prefs.timelineBackgroundImage
            prefs.timelineBackgroundImage = name
            if !old.isEmpty {
                LumenFiles.deleteBackgroundImage(named: old)
            }
            try? context.save()
            backgroundPicker = nil
            toast.show("时间线背景已更新")
        }
    }
}

// MARK: - Notification settings

struct NotificationSettingsView: View {
    @Query private var preferences: [AppPreferences]

    var body: some View {
        Group {
            if let prefs = preferences.first {
                NotificationForm(prefs: prefs)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LumenBackground())
            }
        }
        .navigationTitle("提醒设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct NotificationForm: View {
    @Environment(\.modelContext) private var context
    @Bindable var prefs: AppPreferences

    @State private var authorizationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Form {
            Section {
                Toggle("系统提醒", isOn: $prefs.notificationsEnabled)
                LabeledContent("通知权限", value: statusLabel)
                if authorizationStatus == .notDetermined || authorizationStatus == .denied {
                    Button("请求通知权限") { requestAuthorization() }
                }
            } header: {
                Text("通知")
            } footer: {
                Text("关闭后不再安排任何本地提醒，已安排的提醒会在下次启动时清除。")
            }

            if prefs.notificationsEnabled {
                Section {
                    Toggle("作业提醒", isOn: $prefs.assignmentNotificationsEnabled)
                    if prefs.assignmentNotificationsEnabled {
                        ScheduleTemplateEditor(offsets: $prefs.assignmentTemplateMinutes)
                    }
                    Toggle("考试提醒", isOn: $prefs.examNotificationsEnabled)
                    if prefs.examNotificationsEnabled {
                        ScheduleTemplateEditor(offsets: $prefs.examTemplateMinutes)
                    }
                } header: {
                    Text("作业与考试")
                } footer: {
                    Text("默认：作业提前 3 天 / 1 天 / 6 小时 / 1 小时；考试提前 1 周 / 2 天 / 2 小时 / 30 分钟。")
                }

                Section {
                    Toggle("日程提醒", isOn: $prefs.scheduleNotificationsEnabled)
                    if prefs.scheduleNotificationsEnabled {
                        ScheduleTemplateEditor(offsets: $prefs.scheduleTemplateMinutes)
                    }
                    Toggle("通知截止提醒", isOn: $prefs.noticeNotificationsEnabled)
                    if prefs.noticeNotificationsEnabled {
                        ScheduleTemplateEditor(offsets: $prefs.noticeTemplateMinutes)
                    }
                } header: {
                    Text("日程与通知")
                }

                Section {
                    Toggle("假期提醒", isOn: $prefs.vacationNotificationsEnabled)
                } header: {
                    Text("假期")
                } footer: {
                    Text("假期开始前与结束前 24 小时各提醒一次；结束前会汇总未完成的假期作业。")
                }

                Section {
                    Toggle("旅程提醒", isOn: $prefs.tripNotificationsEnabled)
                    if prefs.tripNotificationsEnabled {
                        ScheduleTemplateEditor(offsets: $prefs.tripTemplateMinutes)
                    }
                } header: {
                    Text("旅程")
                } footer: {
                    Text("按所选提前量提醒旅程出发，以及尚未开始的旅程事件。旅程功能需要 Lumen Unlimited。")
                }

                Section {
                    Toggle("安静时段", isOn: $prefs.quietHoursEnabled)
                    if prefs.quietHoursEnabled {
                        DatePicker(
                            "开始",
                            selection: timeBinding(\.quietStartMinute),
                            displayedComponents: .hourAndMinute
                        )
                        DatePicker(
                            "结束",
                            selection: timeBinding(\.quietEndMinute),
                            displayedComponents: .hourAndMinute
                        )
                        Toggle("周末全天安静", isOn: $prefs.weekendQuiet)
                    }
                } header: {
                    Text("安静时段")
                } footer: {
                    Text("落在安静时段内的提醒会顺延到时段结束后发送，不会丢失。")
                }

                Section {
                    Toggle("按模块分组", isOn: $prefs.groupNotifications)
                    Stepper(value: $prefs.defaultSnoozeMinutes, in: 5...120, step: 5) {
                        LabeledContent("稍后提醒", value: "\(prefs.defaultSnoozeMinutes) 分钟")
                    }
                    Toggle("考试提醒全屏呈现", isOn: $prefs.examFullScreen)
                    Toggle("锁屏隐藏课程名", isOn: $prefs.hideCourseOnLockScreen)
                } header: {
                    Text("提醒样式")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .task { await refreshAuthorization() }
        .onChange(of: prefs.notificationsEnabled) { _, enabled in
            if enabled { requestAuthorization() }
            persistAndRefresh()
        }
        .onChange(of: notificationStamp) { _, _ in
            persistAndRefresh()
        }
        .onDisappear {
            persistAndRefresh()
        }
        .lumenAnimate(prefs.notificationsEnabled)
        .lumenAnimate(prefs.assignmentNotificationsEnabled)
        .lumenAnimate(prefs.examNotificationsEnabled)
        .lumenAnimate(prefs.scheduleNotificationsEnabled)
        .lumenAnimate(prefs.noticeNotificationsEnabled)
        .lumenAnimate(prefs.vacationNotificationsEnabled)
        .lumenAnimate(prefs.tripNotificationsEnabled)
        .lumenAnimate(prefs.quietHoursEnabled)
    }

    private var notificationStamp: String {
        [
            prefs.assignmentNotificationsEnabled.description,
            prefs.examNotificationsEnabled.description,
            prefs.scheduleNotificationsEnabled.description,
            prefs.noticeNotificationsEnabled.description,
            prefs.vacationNotificationsEnabled.description,
            prefs.tripNotificationsEnabled.description,
            prefs.assignmentTemplateMinutes.map(String.init).joined(separator: ","),
            prefs.examTemplateMinutes.map(String.init).joined(separator: ","),
            prefs.scheduleTemplateMinutes.map(String.init).joined(separator: ","),
            prefs.noticeTemplateMinutes.map(String.init).joined(separator: ","),
            prefs.tripTemplateMinutes.map(String.init).joined(separator: ","),
            prefs.quietHoursEnabled.description,
            String(prefs.quietStartMinute),
            String(prefs.quietEndMinute),
            prefs.weekendQuiet.description,
            prefs.groupNotifications.description,
            String(prefs.defaultSnoozeMinutes),
            prefs.examFullScreen.description,
            prefs.hideCourseOnLockScreen.description
        ].joined(separator: "|")
    }

    private func persistAndRefresh() {
        prefs.updatedAt = .now
        try? context.save()
        let context = context
        Task { await LumenNotificationService.shared.refresh(context: context) }
    }

    private var statusLabel: String {
        switch authorizationStatus {
        case .authorized, .provisional, .ephemeral: return "已允许"
        case .denied: return "已拒绝"
        case .notDetermined: return "未请求"
        @unknown default: return "未知"
        }
    }

    private func refreshAuthorization() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    private func requestAuthorization() {
        Task {
            do {
                _ = try await UNUserNotificationCenter.current()
                    .requestAuthorization(options: [.alert, .badge, .sound])
                await refreshAuthorization()
            } catch {
                // The settings row reflects the resulting status either way.
                await refreshAuthorization()
            }
        }
    }

    private func timeBinding(_ keyPath: ReferenceWritableKeyPath<AppPreferences, Int>) -> Binding<Date> {
        Binding(
            get: { TimeFields.date(forMinute: prefs[keyPath: keyPath]) },
            set: { newValue in
                prefs[keyPath: keyPath] = TimeFields.minute(from: newValue)
            }
        )
    }
}

private struct ScheduleTemplateEditor: View {
    @Binding var offsets: [Int]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(ReminderPreset.editable, id: \.self) { minutes in
                    FilterChip(
                        title: ReminderText.offsetLabel(minutes),
                        isSelected: offsets.contains(minutes)
                    ) {
                        if let index = offsets.firstIndex(of: minutes) {
                            offsets.remove(at: index)
                        } else {
                            offsets.append(minutes)
                        }
                        offsets = Array(Set(offsets)).sorted(by: >)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)

        Text(
            offsets.isEmpty
                ? "未启用提醒点"
                : offsets.sorted(by: >).map(ReminderText.offsetLabel).joined(separator: "、")
        )
        .font(.caption)
        .foregroundStyle(offsets.isEmpty ? Color.lumenInkSecondary : Color.lumenAccent)
    }
}
