import SwiftUI

struct WatchSyncView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        List {
            labeled("iPhone", session.isReachable ? "已连接" : "未打开或未连接")
            if let lastSyncAt = session.lastSyncAt {
                labeled("上次同步", lastSyncAt.formatted(date: .omitted, time: .shortened))
            }
            labeled("课程", "\(session.snapshot.courses.count)")
            labeled("作业", "\(session.snapshot.pendingAssignments.count) 待完成")
            labeled("考试", "\(session.snapshot.pendingExams.count) 待完成")
            if let lastError = session.lastError, !lastError.isEmpty {
                Text(lastError)
                    .font(.caption2)
                    .foregroundStyle(WatchPalette.coral(scheme))
            }
            Button {
                session.requestSnapshot()
            } label: {
                Label(session.isSyncing ? "正在同步…" : "立即同步", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(session.isSyncing)
        }
        .navigationTitle("同步")
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(WatchPalette.inkSecondary(scheme))
            Text(value)
                .font(.headline)
        }
    }
}
