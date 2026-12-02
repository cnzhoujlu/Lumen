import SwiftUI
import SwiftData
import PhotosUI
import ImageIO
import UIKit

// MARK: - Screenshot / photo import
//
// One or many images, fully local Vision OCR, then heuristic segmentation into
// assignments, exams and notices. Pasting long notice text is supported too.

struct ScreenshotImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Course.name) private var courses: [Course]

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var drafts: [EntryDraft] = []
    @State private var busy = false
    @State private var pastedText = ""
    @State private var pasteExpanded = false
    @State private var lastOCRText = ""
    @State private var aiBusy = false
    @State private var showAISettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                importCard
                pasteCard

                if drafts.isEmpty {
                    LumenEmptyState(
                        title: "还没有识别结果",
                        message: "选择截图后会在本机识别文字，并按卡片间距拆分多条目。也可以粘贴通知全文。",
                        systemImage: "text.viewfinder"
                    )
                    .lumenCard()
                } else {
                    draftsHeader
                    ForEach($drafts) { $draft in
                        draftCard($draft)
                    }
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 150)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("识图导入")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .disabled(drafts.isEmpty || busy)
                    .accessibilityIdentifier("ocr.save")
            }
        }
        .overlay {
            if busy {
                ProgressView("本地识别中…")
                    .padding(LumenSpacing.xl)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .sheet(isPresented: $showAISettings) {
            NavigationStack {
                AISettingsView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { showAISettings = false }
                        }
                    }
            }
        }
    }

    // MARK: Cards

    private var importCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.md) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenAccentSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text("从截图识别")
                        .font(.headline)
                    Text("支持一次选择多张，识别作业、考试与通知")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
            }

            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                Label("选择截图", systemImage: "photo.on.rectangle.angled")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Capsule().fill(Color.lumenAccentSoft))
                    .foregroundStyle(Color.lumenAccent)
            }
            .accessibilityIdentifier("ocr.picker")
            .onChange(of: pickerItems) { _, items in
                recognize(items)
            }

            NavigationLink(value: Route.timetableImport) {
                Label("识别整张课表", systemImage: "tablecells")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)

            Button {
                runAI()
            } label: {
                HStack {
                    Label("AI 处理", systemImage: "sparkles")
                    Spacer()
                    if aiBusy { ProgressView() }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenViolet)
            .disabled(aiBusy || lastOCRText.isEmpty)
            .accessibilityIdentifier("ocr.ai")

            Text(AIService.shared.isConfigured
                 ? "AI 处理使用你自己的模型与 API Key，仅本机请求。"
                 : "AI 处理需要先在「设置 → AI 功能设置」里配置自己的模型和 API Key；云端 AI 识别正在构建。")
                .font(.caption2)
                .foregroundStyle(AIService.shared.isConfigured ? Color.lumenInkSecondary : Color.lumenAmber)

            Text("本地 Vision 识别不会上传截图。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .lumenCard()
    }

    private var pasteCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Button {
                pasteExpanded.toggle()
            } label: {
                HStack {
                    Label("粘贴通知全文识别", systemImage: "doc.text.magnifyingglass")
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Spacer()
                    Image(systemName: pasteExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .buttonStyle(.plain)

            if pasteExpanded {
                TextEditor(text: $pastedText)
                    .frame(minHeight: 120)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurfaceAlt))
                    .accessibilityIdentifier("ocr.paste")

                Button {
                    let parsed = EntryExtractor.noticeDrafts(from: pastedText, reference: Date())
                    if parsed.isEmpty {
                        toast.show("没有解析到通知，请检查是否包含截止时间或通知关键词")
                    } else {
                        drafts.append(contentsOf: parsed)
                        toast.show("解析到 \(parsed.count) 条通知")
                        pastedText = ""
                    }
                } label: {
                    Label("解析全文", systemImage: "wand.and.stars")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("ocr.parse")
            }
        }
        .lumenCard()
    }

    private var draftsHeader: some View {
        HStack {
            Text("识别结果")
                .font(.headline)
            Spacer()
            Text("\(drafts.count) 条")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .accessibilityIdentifier("ocr.results")
    }

    private func draftCard(_ draft: Binding<EntryDraft>) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Picker("类型", selection: draft.kind) {
                    ForEach(EntryDraftKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("ocr.draft.kind")

                Button(role: .destructive) {
                    drafts.removeAll { $0.id == draft.wrappedValue.id }
                } label: {
                    Image(systemName: "trash")
                        .font(.footnote)
                }
                .buttonStyle(.plain)
                .padding(.leading, LumenSpacing.sm)
            }

            TextField("标题", text: draft.title)
                .textFieldStyle(.roundedBorder)

            if !draft.wrappedValue.courseName.isEmpty {
                Text("课程：\(draft.wrappedValue.courseName)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }

            DatePicker("日期", selection: draft.dueDate, displayedComponents: .date)
            DatePicker(
                "时间",
                selection: Binding(
                    get: { TimeFields.date(forMinute: draft.wrappedValue.dueMinute) },
                    set: { draft.wrappedValue.dueMinute = TimeFields.minute(from: $0) }
                ),
                displayedComponents: .hourAndMinute
            )

            TextField("备注（提交方式等）", text: draft.notes, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)

            if !draft.wrappedValue.sourcePlatform.isEmpty {
                Label("识别来源：\(draft.wrappedValue.sourcePlatform)", systemImage: "app.badge")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
    }

    // MARK: Actions

    private func recognize(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        busy = true
        let courseNames = courses.map(\.name)

        Task {
            var newDrafts: [EntryDraft] = []
            var collectedText = ""
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { continue }
                do {
                    let lines = try await OCRService.recognizeLines(in: image)
                    collectedText += OCRService.orderedText(lines) + "\n"
                    let reference = captureDate(from: data)
                    newDrafts += EntryExtractor.drafts(
                        fromLines: lines,
                        reference: reference,
                        knownCourses: courseNames
                    )
                } catch {
                    toast.show("有一张图片未能识别")
                }
            }

            lastOCRText = collectedText.trimmingCharacters(in: .whitespacesAndNewlines)
            drafts.append(contentsOf: newDrafts)
            pickerItems = []
            busy = false
            toast.show(newDrafts.isEmpty ? "没有识别到可导入的条目" : "识别到 \(newDrafts.count) 条")
        }
    }

    private func runAI() {
        guard AIService.shared.isConfigured else {
            showAISettings = true
            return
        }
        guard !lastOCRText.isEmpty else {
            toast.show("请先识别一张截图")
            return
        }
        aiBusy = true
        Task {
            do {
                let extracted = try await AIService.shared.processEntries(
                    text: lastOCRText,
                    knownCourses: courses.map(\.name)
                )
                drafts.append(contentsOf: extracted)
                toast.show("AI 提取到 \(extracted.count) 条")
            } catch {
                toast.show((error as? LocalizedError)?.errorDescription ?? "AI 处理失败")
            }
            aiBusy = false
        }
    }

    private func captureDate(from data: Data) -> Date {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let original = exif[kCGImagePropertyExifDateTimeOriginal] as? String else {
            return Date()
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: original) ?? Date()
    }

    private func save() {
        guard !drafts.isEmpty else { return }
        for draft in drafts {
            let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            let course = courses.first { $0.name == draft.courseName }

            switch draft.kind {
            case .assignment:
                let assignment = Assignment(
                    title: title,
                    courseName: draft.courseName,
                    dueDate: draft.dueDate,
                    dueMinute: draft.dueMinute,
                    notes: draft.notes,
                    sourcePlatform: draft.sourcePlatform,
                    importedFromScreenshot: true,
                    course: course
                )
                context.insert(assignment)

            case .exam:
                let exam = Exam(
                    title: title,
                    courseName: draft.courseName,
                    date: draft.dueDate,
                    startMinute: draft.dueMinute,
                    endMinute: min(draft.dueMinute + 90, 23 * 60 + 59),
                    notes: draft.notes,
                    course: course
                )
                context.insert(exam)

            case .notice:
                let notice = Notice(
                    title: title,
                    summary: draft.notes,
                    deadlineDate: draft.dueDate,
                    deadlineMinute: draft.dueMinute,
                    urgencyLevel: 2
                )
                context.insert(notice)
            }
        }
        try? context.save()
        toast.show("已导入 \(drafts.count) 条")
        dismiss()
    }
}
