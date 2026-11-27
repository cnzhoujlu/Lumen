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
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MistakeBookView: View {
    var body: some View {
        NextBatchView(
            title: "错题本",
            subtitle: "错题录入、裁切、OCR 详情与组卷 PDF 会在下一批接入。",
            bullets: [
                "拍照或从相册导入，Core Image 裁切、旋转与增强",
                "Vision 文字识别后自动拆分题干、选项、答案与解析",
                "复习计数与正确率，以及按课程筛选",
                "组卷导出 PDF（PDFKit），可选是否附答案"
            ]
        )
    }
}

struct MistakeEditorView: View {
    var body: some View {
        NextBatchView(
            title: "录入错题",
            subtitle: "编辑器随错题本模块一起交付。",
            bullets: ["题干、选项、答案、解析", "题图与自动识别", "课程与题型"]
        )
    }
}

struct MistakeDetailView: View {
    let mistakeID: String

    var body: some View {
        NextBatchView(
            title: "错题详情",
            subtitle: "详情页随错题本模块一起交付。",
            bullets: ["题目与答案分栏", "复习记录", "删除与重新识别"]
        )
    }
}

struct MistakePaperView: View {
    var body: some View {
        NextBatchView(
            title: "组卷",
            subtitle: "试卷生成随错题本模块一起交付。",
            bullets: ["选择题目与顺序", "A4 排版", "导出与分享 PDF"]
        )
    }
}

struct ResourceLibraryView: View {
    var body: some View {
        NextBatchView(
            title: "资料库",
            subtitle: "文件导入、阅读进度与笔记会在下一批接入。",
            bullets: [
                "从“文件”导入 PDF、课件与图片，使用安全作用域书签长期保留访问权限",
                "按课程筛选，记录进度与上次阅读位置",
                "每份资料可以追加笔记"
            ]
        )
    }
}

struct ResourceDetailView: View {
    let resourceID: String

    var body: some View {
        NextBatchView(
            title: "资料详情",
            subtitle: "详情页随资料库模块一起交付。",
            bullets: ["预览与进度", "课程绑定", "笔记"]
        )
    }
}

struct XuexitongView: View {
    var body: some View {
        NextBatchView(
            title: "学习通同步",
            subtitle: "登录与同步会在下一批接入。",
            bullets: [
                "WKWebView 登录并保存 Cookie",
                "URLSession 拉取作业与考试，按 externalKey 去重",
                "同步结果写入通知模块"
            ]
        )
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
