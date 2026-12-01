import SwiftUI
import SwiftData
import UIKit

// MARK: - Account security / deletion

struct AccountSecurityView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @State private var pending = false
    @State private var deleteAfter: Date?
    @State private var showRequestConfirm = false
    @State private var busy = false

    var body: some View {
        Form {
            if let session = auth.session {
                Section {
                    LabeledContent("登录方式", value: session.loginMethod ?? "未知")
                    LabeledContent("账号 ID", value: session.userID)
                } header: {
                    Text("当前账号")
                }
            }

            Section {
                if pending {
                    LabeledContent("状态", value: "注销冻结中")
                    if let deleteAfter {
                        LabeledContent("删除时间", value: deleteAfter.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("撤回注销申请") {
                        cancelDeletion()
                    }
                    .disabled(busy)
                } else {
                    Button("申请注销账号", role: .destructive) {
                        showRequestConfirm = true
                    }
                    .disabled(busy)
                }
            } header: {
                Text("注销账号")
            } footer: {
                Text("提交后账号进入 15 天冻结期，期间可以撤回；到期后删除或匿名化云端数据。仅存于本机的数据请先在「云端数据管理」导出，或自行清理。")
            }

            Section {
                NavigationLink(value: Route.cloudData) {
                    Label("云端数据管理", systemImage: "externaldrive.badge.icloud")
                }
            } footer: {
                Text("可以按类别删除已上传的云端副本；删除云端副本不会自动删除本机数据。")
            }
        }
        .navigationTitle("账号与安全")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadStatus() }
        .confirmationDialog("确认申请注销？", isPresented: $showRequestConfirm, titleVisibility: .visible) {
            Button("申请注销", role: .destructive) { requestDeletion() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("账号会冻结 15 天，期间可撤回。到期后云端数据将被删除或匿名化。")
        }
    }

    private func loadStatus() async {
        let result = await CloudSyncService.shared.accountDeletionStatus()
        pending = result.0
        deleteAfter = result.1
    }

    private func requestDeletion() {
        busy = true
        Task {
            let result = await CloudSyncService.shared.requestAccountDeletion()
            busy = false
            if result.0 {
                pending = true
                deleteAfter = result.2
                toast.show(result.1.isEmpty ? "注销申请已提交" : result.1)
            } else {
                toast.show(result.1.isEmpty ? "提交失败" : result.1)
            }
        }
    }

    private func cancelDeletion() {
        busy = true
        Task {
            let result = await CloudSyncService.shared.cancelAccountDeletion()
            busy = false
            if result.0 {
                pending = false
                deleteAfter = nil
                toast.show(result.1.isEmpty ? "已撤回注销申请" : result.1)
            } else {
                toast.show(result.1.isEmpty ? "撤回失败" : result.1)
            }
        }
    }
}

// MARK: - Cloud data

struct CloudDataView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast

    @Query private var courses: [Course]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query private var schedules: [ScheduleItem]
    @Query private var gpa: [GPARecord]
    @Query private var ledger: [LedgerEntry]
    @Query private var focus: [FocusSessionRecord]

    @State private var confirmCategory: String?
    @State private var exportURL: URL?
    @State private var busy = false

    var body: some View {
        List {
            Section {
                row("日程 / 课程 / 作业 / 考试 / 通知", "\(courses.count + assignments.count + exams.count + notices.count + schedules.count) 条", category: "schedule")
                row("个人资料（用户名 / 头像）", "1 份", category: "profile")
                row("GPA / 账本（仅你开启同步时存在）", "\(gpa.count + ledger.count) 条", category: "study")
            } header: {
                Text("已同步的云端数据")
            } footer: {
                Text("删除只影响云端副本，本机数据仍保留。下次同步前不会重新上传。")
            }

            Section {
                LabeledContent("GPA 成绩", value: "\(gpa.count) 条 · 仅本机")
                LabeledContent("账本", value: "\(ledger.count) 条 · 仅本机")
                LabeledContent("专注记录", value: "\(focus.count) 条 · 仅本机")
            } header: {
                Text("默认不同步")
            } footer: {
                Text("GPA、账本、专注记录默认只保存在本机；只有你在设置中逐项允许后才会同步。")
            }

            Section {
                Button {
                    exportLocalData()
                } label: {
                    Label("导出本机数据（JSON）", systemImage: "square.and.arrow.up")
                }
                NavigationLink(value: Route.accountSecurity) {
                    Label("账号与安全", systemImage: "lock.shield")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("云端数据管理")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("删除云端副本？", isPresented: Binding(
            get: { confirmCategory != nil },
            set: { if !$0 { confirmCategory = nil } }
        ), titleVisibility: .visible) {
            Button("删除云端副本", role: .destructive) {
                if let category = confirmCategory { clear(category) }
                confirmCategory = nil
            }
            Button("取消", role: .cancel) { confirmCategory = nil }
        } message: {
            Text("本机数据不会被删除；下次同步前不会重新上传。")
        }
        .sheet(isPresented: Binding(
            get: { exportURL != nil },
            set: { if !$0 { exportURL = nil } }
        )) {
            if let exportURL {
                ActivityView(items: [exportURL])
            }
        }
    }

    private func row(_ title: String, _ value: String, category: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline)
                Text(value).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer()
            Button("删除云端") { confirmCategory = category }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenCoral)
                .disabled(busy)
        }
    }

    private func clear(_ category: String) {
        busy = true
        Task {
            let result = await CloudSyncService.shared.clearCloudData(category: category)
            busy = false
            toast.show(result.1.isEmpty ? (result.0 ? "云端副本已删除" : "删除失败") : result.1)
        }
    }

    private func exportLocalData() {
        var payload: [String: Any] = [
            "exported_at": ISO8601DateFormatter().string(from: .now),
            "courses": courses.map { ["name": $0.name, "teacher": $0.teacher] },
            "assignments": assignments.map { ["title": $0.title, "due": ISO8601DateFormatter().string(from: $0.dueDateTime)] },
            "exams": exams.map { ["title": $0.title, "start": ISO8601DateFormatter().string(from: $0.startDateTime)] },
            "notices": notices.map { ["title": $0.title] },
            "schedules": schedules.map { ["title": $0.title, "date": ISO8601DateFormatter().string(from: $0.date)] },
            "gpa": gpa.map { ["course": $0.courseName, "credits": $0.credits, "score": $0.score, "point": $0.gradePoint] },
            "ledger": ledger.map { ["title": $0.title, "amount": $0.amount, "income": $0.isIncome, "category": $0.category] },
            "focus": focus.map {
                [
                    "title": $0.title,
                    "focused": $0.focusedSeconds,
                    "away": $0.awaySeconds,
                    "breaks": $0.breaks
                ]
            }
        ]
        payload["counts"] = [
            "courses": courses.count,
            "assignments": assignments.count,
            "exams": exams.count,
            "notices": notices.count,
            "schedules": schedules.count,
            "gpa": gpa.count,
            "ledger": ledger.count,
            "focus": focus.count
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Lumen-export.json")
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            toast.show("导出失败")
        }
    }
}
