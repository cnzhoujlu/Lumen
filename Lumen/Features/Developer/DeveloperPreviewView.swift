import SwiftUI
import SwiftData
import UIKit
import Foundation
import UserNotifications

// MARK: - Developer preview
//
// Reachable by any signed-in user who enters the shared developer passcode.
// It can seed the rich demo data set, mask teacher names, simulate latency and
// clear local cache/state.

struct DeveloperPreviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Environment(AuthStore.self) private var auth
    @EnvironmentObject private var entitlements: EntitlementStore

    @Query private var courses: [Course]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query private var schedules: [ScheduleItem]
    @Query private var mistakes: [Mistake]
    @Query private var resources: [StudyResource]

    @State private var seedAssignments = true
    @State private var seedTimeline = true
    @State private var seedMistakes = false
    @State private var seedResources = false
    @State private var maskNames = true
    @State private var testKind = 0
    @State private var testDelay = 5.0

    @AppStorage("lumen.dev.logLevel") private var logLevel = "info"

    var body: some View {
        Form {
            Section {
                Toggle("课程与课表", isOn: .constant(true))
                    .disabled(true)
                Toggle("作业", isOn: $seedAssignments)
                Toggle("考试 / 通知 / 日程", isOn: $seedTimeline)
                Toggle("错题本", isOn: $seedMistakes)
                Toggle("资料库", isOn: $seedResources)
                Toggle("人名脱敏", isOn: $maskNames)

                Button {
                    fillDemoData()
                } label: {
                    Label("填充示例数据", systemImage: "wand.and.stars")
                }
            } header: {
                Text("数据填充")
            } footer: {
                Text("已有课程时会拒绝重复填充；人名脱敏会把教师姓名改写为「姓**」。")
            }

            Section {
                Picker("日志级别", selection: $logLevel) {
                    Text("Debug").tag("debug")
                    Text("Info").tag("info")
                    Text("Warning").tag("warn")
                    Text("Error").tag("error")
                }

                Button {
                    clearCache()
                } label: {
                    Label("清空本地缓存", systemImage: "internaldrive")
                }

                Button {
                    resetDemoData()
                } label: {
                    Label("重置演示数据", systemImage: "arrow.counterclockwise")
                }
            } header: {
                Text("调试")
            } footer: {
                Text("日志级别仅影响本机调试输出。")
            }

            Section {
                LabeledContent("课程", value: "\(courses.count)")
                LabeledContent("作业", value: "\(assignments.count)")
                LabeledContent("考试", value: "\(exams.count)")
                LabeledContent("通知", value: "\(notices.count)")
                LabeledContent("日程", value: "\(schedules.count)")
                LabeledContent("错题", value: "\(mistakes.count)")
                LabeledContent("资料", value: "\(resources.count)")
            } header: {
                Text("本地数据")
            }

            Section {
                Toggle(
                    "模拟免费版用户",
                    isOn: Binding(
                        get: { entitlements.isSimulatingFree },
                        set: { entitlements.setSimulatingFree($0) }
                    )
                )
                Text(entitlements.isSimulatingFree ? "当前正在模拟免费版：云同步、截图识别和高级工具箱会被锁定。" : "开启后只改变本机权益体验，不会修改本地数据、云端数据或真实订阅状态。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            } header: {
                Text("订阅模拟")
            } footer: {
                Text("仅用于开发者预览。关闭开关即可恢复真实权益。")
            }

            Section {
                Picker("通知形式", selection: $testKind) {
                    Text("普通通知").tag(0)
                    Text("作业提醒").tag(1)
                    Text("考试提醒").tag(2)
                }
                Stepper(value: $testDelay, in: 1...3600, step: 1) {
                    LabeledContent("发送延迟", value: "\(Int(testDelay)) 秒")
                }
                HStack(spacing: 8) {
                    Button("5 秒后") { testDelay = 5 }
                    Button("30 秒后") { testDelay = 30 }
                    Button("5 分钟后") { testDelay = 300 }
                }
                .font(.caption)
                Button {
                    Task {
                        let ok = await LumenNotificationService.shared.sendTest(kind: testKind, after: testDelay)
                        toast.show(ok ? "测试通知已安排" : "通知发送失败，请检查系统权限")
                    }
                } label: {
                    Label("发送测试通知", systemImage: "bell.badge")
                }
            } header: {
                Text("通知测试")
            } footer: {
                Text("测试通知完全在本机安排；可用来验证权限、横幅、声音与延迟发送。")
            }

            Section {
                Button {
                    resetOnboarding()
                } label: {
                    Label("重置引导与偏好", systemImage: "arrow.counterclockwise")
                }

                Button(role: .destructive) {
                    clearLocalData()
                } label: {
                    Label("清空本地学习数据", systemImage: "trash")
                }

                Button(role: .destructive) {
                    auth.signOut()
                    dismiss()
                } label: {
                    Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } header: {
                Text("账号与重置")
            }
        }
        .onChange(of: maskNames) { _, enabled in
            if enabled {
                maskPersonNames()
                try? context.save()
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("开发者预览")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func clearCache() {
        URLCache.shared.removeAllCachedResponses()
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
           let items = try? FileManager.default.contentsOfDirectory(at: caches, includingPropertiesForKeys: nil) {
            for item in items {
                try? FileManager.default.removeItem(at: item)
            }
        }
        toast.show("本地缓存已清空")
    }

    private func resetDemoData() {
        do {
            try LumenSeeder.clearStudyData(context)
            MockDataManager.seed(into: context, options: .all)
            if maskNames { maskPersonNames() }
            try? context.save()
            toast.show("演示数据已重置")
        } catch {
            toast.show("重置失败")
        }
    }

    private func fillDemoData() {
        guard courses.isEmpty else {
            toast.show("已有课程数据，请先清空")
            return
        }

        var options = MockDataManager.SeedOptions()
        options.assignments = seedAssignments
        options.timeline = seedTimeline
        options.mistakes = seedMistakes
        options.resources = seedResources
        MockDataManager.seed(into: context, options: options)

        if maskNames {
            maskPersonNames()
        }
        try? context.save()
        toast.show("示例数据已填充")
    }

    private func maskPersonNames() {
        let items = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        for course in items {
            course.teacher = masked(course.teacher)
            course.updatedAt = .now
            for slot in course.slots {
                slot.teacher = masked(slot.teacher)
                slot.updatedAt = .now
            }
        }
        if let name = auth.session?.displayName, !name.isEmpty {
            auth.updateDisplayName(masked(name))
        }
    }

    private func masked(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first, !trimmed.hasSuffix("**") else { return trimmed }
        return "\(first)**"
    }

    private func copyDiagnostics() {
        let text = """
        device: \(DeviceIdentity.current)
        courses: \(courses.count), assignments: \(assignments.count), exams: \(exams.count)
        notices: \(notices.count), schedules: \(schedules.count)
        """
        UIPasteboard.general.string = text
        toast.show("诊断信息已复制")
    }

    private func resetOnboarding() {
        let prefs = (try? context.fetch(FetchDescriptor<AppPreferences>()))?.first
        prefs?.setupGuideSeen = false
        prefs?.updatedAt = .now
        try? context.save()
        toast.show("引导状态已重置")
    }

    private func clearLocalData() {
        do {
            try LumenSeeder.clearStudyData(context)
            toast.show("本地数据已清空")
        } catch {
            toast.show("清空失败")
        }
    }
}
