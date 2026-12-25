import SwiftUI
import WatchConnectivity

struct WatchSettingsView: View {
    @ObservedObject private var session = PhoneWatchSession.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                statusCard
                countsCard
                syncCard
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.sm)
            .padding(.bottom, 132)
        }
        .background(LumenBackground())
        .navigationTitle("Apple Watch")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            session.syncNow()
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.md) {
                Image(systemName: "applewatch")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(width: 40, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.lumenAccentSoft)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Text(statusDetail)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
            }

            LumenHairline()

            labeledRow("配对", value: session.isPaired ? "已配对" : "未配对")
            labeledRow("Watch 应用", value: session.isWatchAppInstalled ? "已安装" : "未安装")
            labeledRow("即时连接", value: session.isReachable ? "可同步" : "等待手表打开")
            if let lastSyncAt = session.lastSyncAt {
                labeledRow("上次同步", value: lastSyncAt.formatted(date: .abbreviated, time: .shortened))
            }
            if let lastError = session.lastError, !lastError.isEmpty {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(Color.lumenCoral)
            }
        }
        .lumenCard()
    }

    private var countsCard: some View {
        let snapshot = session.lastSnapshot
        return VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("手表上的日常内容")
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            labeledRow("课程", value: "\(snapshot?.courses.count ?? 0) 门")
            labeledRow("日程", value: "\(snapshot?.schedules.count ?? 0) 项")
            labeledRow("待完成作业", value: "\(snapshot?.pendingAssignments.count ?? 0) 项")
            labeledRow("待完成考试", value: "\(snapshot?.pendingExams.count ?? 0) 项")
        }
        .lumenCard()
    }

    private var syncCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Button {
                session.syncNow()
            } label: {
                Label("立即同步到手表", systemImage: "arrow.triangle.2.circlepath")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)

            Text("手表只显示日程、作业、考试和课程。在手表上勾选完成或恢复后，会写回手机上的同一份数据。Studybuddy 和工具箱不会出现在手表上。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .lumenCard()
    }

    private var statusTitle: String {
        if !WCSession.isSupported() { return "当前设备不支持手表同步" }
        if !session.isPaired { return "尚未配对 Apple Watch" }
        if !session.isWatchAppInstalled { return "手表上还没有 Lumen" }
        return "已连接 Apple Watch"
    }

    private var statusDetail: String {
        if session.isReachable { return "手表已打开，数据会马上更新。" }
        if session.isWatchAppInstalled { return "打开手表上的 Lumen 后即可即时同步。" }
        return "在配对的 Apple Watch 上安装 Lumen 后，日常安排会自动出现。"
    }

    private func labeledRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Color.lumenInk)
            Spacer()
            Text(value)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .font(.subheadline)
    }
}
