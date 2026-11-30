import SwiftUI

/// Honest placeholder for the modules that land in the next batch. It keeps
/// navigation complete and tells the user (and the next developer) exactly what
/// is missing, instead of showing a fake empty state.
struct NextBatchView: View {
    let title: String
    let subtitle: String
    let bullets: [String]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.xl) {
                VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                    Text(subtitle)
                        .font(.body)
                        .foregroundStyle(Color.lumenInkSecondary)
                }

                VStack(alignment: .leading, spacing: LumenSpacing.md) {
                    ForEach(bullets, id: \.self) { item in
                        HStack(alignment: .top, spacing: LumenSpacing.sm) {
                            Image(systemName: "circle.dashed")
                                .font(.footnote)
                                .foregroundStyle(Color.lumenAccent)
                                .padding(.top, 2)
                            Text(item)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .lumenCard()

                Text("这一批已完成：工程与 CI、数据模型、设计系统、首页、时间线、作业/考试/日程/通知的列表与表单、课程与课节设置、设置与提醒设置。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 168)
        }
        .background(LumenBackground())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DeveloperPreviewView: View {
    var body: some View {
        NextBatchView(
            title: "开发者预览",
            subtitle: "用于截图与演示的本地数据预览。",
            bullets: ["生成示例学期与课表", "生成示例作业、考试与通知", "一键退出并恢复真实数据"]
        )
    }
}
