import WidgetKit
import SwiftUI
import ActivityKit

// MARK: - Live Activity / Dynamic Island
//
// Mirrors the in-app countdown: lock screen card, compact island pill and the
// expanded island with title + subtitle.

struct CountdownLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CountdownAttributes.self) { context in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(context.state.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("剩余")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    CountdownTimer(target: context.state.target)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                }
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.65))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.title, systemImage: "hourglass")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownTimer(target: context.state.target)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: "hourglass")
            } compactTrailing: {
                CountdownTimer(target: context.state.target)
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "hourglass")
            }
            .keylineTint(.accentColor)
        }
    }
}

private struct CountdownTimer: View {
    let target: Date

    var body: some View {
        if target > .now {
            Text(timerInterval: Date.now...target, countsDown: true)
        } else {
            Text("已截止")
        }
    }
}
