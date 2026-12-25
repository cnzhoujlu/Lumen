import SwiftUI

struct WatchExamsView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme
    @State private var showDone = false

    private var items: [WatchExam] {
        if showDone {
            return session.snapshot.exams.sorted { $0.startDateTime < $1.startDateTime }
        }
        return session.snapshot.pendingExams
    }

    var body: some View {
        List {
            Toggle("显示已完成", isOn: $showDone)
                .font(.caption)

            if items.isEmpty {
                Text(session.hasData ? "没有待完成的考试" : "还没有同步到考试")
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else {
                ForEach(items) { exam in
                    Button {
                        session.setExamDone(id: exam.id, done: !exam.done)
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: exam.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(exam.done ? WatchPalette.mint(scheme) : WatchPalette.violet(scheme))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exam.title)
                                    .font(.headline)
                                    .foregroundStyle(exam.done ? WatchPalette.inkTertiary(scheme) : WatchPalette.ink(scheme))
                                    .strikethrough(exam.done)
                                    .lineLimit(2)
                                if !exam.courseName.isEmpty {
                                    Text(exam.courseName)
                                        .font(.caption2)
                                        .foregroundStyle(WatchPalette.inkSecondary(scheme))
                                }
                                Text("\(WatchDailyEngine.shortDate(exam.date)) \(WatchDailyEngine.timeRange(exam.startMinute, exam.endMinute, clock24h: session.snapshot.clock24h))")
                                    .font(.caption2)
                                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
                                if !exam.location.isEmpty {
                                    Text(exam.location)
                                        .font(.caption2)
                                        .foregroundStyle(WatchPalette.inkTertiary(scheme))
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("考试")
    }
}
