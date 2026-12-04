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
    let initialImage: UIImage?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    init(initialImage: UIImage? = nil) {
        self.initialImage = initialImage
    }

    @Query(sort: \Course.name) private var courses: [Course]

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var drafts: [EntryDraft] = []
    @State private var busy = false
    @State private var pastedText = ""
    @State private var pasteExpanded = false
    @State private var promptJSON = ""
    @State private var pendingCourseDrafts: [EntryDraft] = []
    @State private var showCoursePrompt = false
    @State private var courseImportMode: CourseImportMode = .append
    @State private var didProcessInitialImage = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                importCard
                pasteCard
                promptCard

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
        .alert("识别到课程，是否添加或覆盖", isPresented: $showCoursePrompt) {
            Button("添加") { commitPendingCourses(mode: .append) }
            Button("覆盖", role: .destructive) { commitPendingCourses(mode: .overwrite) }
            Button("取消", role: .cancel) { pendingCourseDrafts = [] }
        } message: {
            Text("外部 AI 判断这是一张课程表。添加会保留现有课程；覆盖会替换同名课程的时间段。")
        }
        .onAppear(perform: processInitialImage)
    }

    private func processInitialImage() {
        guard !didProcessInitialImage, let image = initialImage else { return }
        didProcessInitialImage = true
        busy = true
        let courseNames = courses.map(\.name)
        Task {
            defer { busy = false }
            do {
                let lines = try await OCRService.recognizeLines(in: image)
                drafts = EntryExtractor.drafts(fromLines: lines, reference: Date(), knownCourses: courseNames)
                toast.show(drafts.isEmpty ? "没有识别到可导入的条目" : "识别到 \(drafts.count) 条")
            } catch {
                toast.show("这张图片未能识别")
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

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.sm) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.lumenViolet)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.lumenViolet.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Prompt 辅助识别")
                        .font(.headline)
                    Text("外部 AI 识图 · 复制 Prompt 和 JSON")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
            }

            Text("把 Prompt 复制到 DeepSeek、豆包等外部 AI，连同图片或文字一起发送；再把返回的 JSON 粘贴回来解析。Lumen 本身不调用任何模型。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                copyPrompt()
            } label: {
                Label("复制 Prompt", systemImage: "doc.on.doc")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenViolet)

            HStack(spacing: 8) {
                Button {
                    copyPromptAndOpen(URL(string: "https://chat.deepseek.com/")!)
                } label: {
                    Label("复制并打开 DeepSeek", systemImage: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.bordered)

                Button {
                    copyPromptAndOpen(URL(string: "https://www.doubao.com/chat/")!)
                } label: {
                    Label("复制并打开豆包", systemImage: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.bordered)
            }

            HStack {
                Text("粘贴外部 AI 返回的 JSON")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer()
                Button("从剪贴板粘贴") {
                    promptJSON = UIPasteboard.general.string ?? ""
                }
                .font(.caption2)
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenAccent)
            }

            TextEditor(text: $promptJSON)
                .frame(minHeight: 130)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurfaceAlt))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                )
                .accessibilityIdentifier("ocr.promptJSON")

            Button {
                parsePromptJSON()
            } label: {
                Label("解析 JSON 并生成条目", systemImage: "square.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(promptJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("ocr.promptParse")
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
                .pickerStyle(.menu)
                .accessibilityIdentifier("ocr.draft.kind")

                Spacer()

                Button(role: .destructive) {
                    drafts.removeAll { $0.id == draft.wrappedValue.id }
                } label: {
                    Image(systemName: "trash")
                        .font(.footnote)
                }
                .buttonStyle(.plain)
            }

            TextField(draft.wrappedValue.kind == .course ? "课程名" : "标题", text: draft.title)
                .textFieldStyle(.roundedBorder)

            Picker("关联课程", selection: draft.courseName) {
                Text("不关联").tag("")
                ForEach(courses) { course in
                    Text(course.name).tag(course.name)
                }
            }
            .font(.subheadline)

            if draft.wrappedValue.kind == .course {
                HStack {
                    TextField("教师", text: draft.teacher)
                    TextField("教室", text: draft.room)
                }
                .textFieldStyle(.roundedBorder)
                .font(.subheadline)

                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { day in
                        Button {
                            if draft.wrappedValue.weekdays.contains(day) {
                                draft.wrappedValue.weekdays.removeAll { $0 == day }
                            } else {
                                draft.wrappedValue.weekdays.append(day)
                                draft.wrappedValue.weekdays.sort()
                            }
                        } label: {
                            Text(ScheduleEngine.weekdaySymbol(day))
                                .font(.caption2)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(draft.wrappedValue.weekdays.contains(day) ? Color.lumenAccentSoft : Color.lumenSurfaceAlt))
                                .foregroundStyle(draft.wrappedValue.weekdays.contains(day) ? Color.lumenAccent : Color.lumenInkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 8) {
                    Stepper("第 \(draft.wrappedValue.startPeriod) 节", value: draft.startPeriod, in: 1...12)
                    Stepper("至 \(draft.wrappedValue.endPeriod) 节", value: draft.endPeriod, in: 1...12)
                }
                .font(.caption)

                HStack(spacing: 8) {
                    Stepper("第 \(draft.wrappedValue.startWeek) 周", value: draft.startWeek, in: 1...30)
                    Stepper("至 \(draft.wrappedValue.endWeek) 周", value: draft.endWeek, in: 1...30)
                }
                .font(.caption)
            } else {
                DatePicker("日期", selection: draft.dueDate, displayedComponents: .date)
                HStack {
                    DatePicker(
                        draft.wrappedValue.kind == .notice ? "活动时间" : "开始",
                        selection: Binding(
                            get: { TimeFields.date(forMinute: draft.wrappedValue.dueMinute) },
                            set: { draft.wrappedValue.dueMinute = TimeFields.minute(from: $0) }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    if draft.wrappedValue.kind == .exam || draft.wrappedValue.kind == .schedule {
                        DatePicker(
                            "结束",
                            selection: Binding(
                                get: { TimeFields.date(forMinute: draft.wrappedValue.endMinute ?? draft.wrappedValue.dueMinute + 60) },
                                set: { draft.wrappedValue.endMinute = TimeFields.minute(from: $0) }
                            ),
                            displayedComponents: .hourAndMinute
                        )
                    }
                }
                TextField("地点", text: draft.location)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 8) {
                Text("颜色").font(.caption).foregroundStyle(Color.lumenInkSecondary)
                ForEach(["blue", "mint", "violet", "amber", "coral"], id: \.self) { key in
                    Button {
                        draft.wrappedValue.colorKey = key
                    } label: {
                        Circle()
                            .fill(Color.lumenAccent(key))
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle().strokeBorder(draft.wrappedValue.colorKey == key ? Color.lumenInk : Color.clear, lineWidth: 2)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("颜色 \(key)")
                }
            }

            TextField("备注（提交方式、考试范围等）", text: draft.notes, axis: .vertical)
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

    private func copyPrompt() {
        UIPasteboard.general.string = PromptImportParser.prompt(courses: courses.map(\.name))
        toast.show("Prompt 已复制")
    }

    private func copyPromptAndOpen(_ url: URL) {
        UIPasteboard.general.string = PromptImportParser.prompt(courses: courses.map(\.name))
        UIApplication.shared.open(url)
    }

    private func parsePromptJSON() {
        do {
            let result = try PromptImportParser.parse(
                promptJSON,
                knownCourses: courses.map(\.name)
            )
            let courseDrafts = result.drafts.filter { $0.kind == .course }
            let otherDrafts = result.drafts.filter { $0.kind != .course }

            if result.isTimetable, !courseDrafts.isEmpty {
                pendingCourseDrafts = courseDrafts
                drafts.append(contentsOf: otherDrafts)
                promptJSON = ""
                showCoursePrompt = true
            } else {
                drafts.append(contentsOf: result.drafts)
                promptJSON = ""
                toast.show("解析到 \(result.drafts.count) 条")
            }
        } catch {
            toast.show((error as? LocalizedError)?.errorDescription ?? "JSON 解析失败")
        }
    }

    private func commitPendingCourses(mode: CourseImportMode) {
        courseImportMode = mode
        drafts.append(contentsOf: pendingCourseDrafts)
        toast.show(mode == .overwrite ? "已覆盖同名课程" : "已添加课程")
        pendingCourseDrafts = []
    }

    private func recognize(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        busy = true
        let courseNames = courses.map(\.name)

        Task {
            var newDrafts: [EntryDraft] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { continue }
                do {
                    let lines = try await OCRService.recognizeLines(in: image)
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

            drafts.append(contentsOf: newDrafts)
            pickerItems = []
            busy = false
            toast.show(newDrafts.isEmpty ? "没有识别到可导入的条目" : "识别到 \(newDrafts.count) 条")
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

        if courseImportMode == .overwrite {
            let names = Set(drafts.filter { $0.kind == .course }.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) })
            for course in courses where names.contains(course.name) {
                for slot in course.slots {
                    context.delete(slot)
                }
            }
        }

        var courseMap: [String: Course] = [:]
        for course in courses { courseMap[course.name] = course }

        for draft in drafts {
            let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            if draft.kind == .course {
                let course: Course
                if let existing = courseMap[title] {
                    course = existing
                    if !draft.teacher.isEmpty { course.teacher = draft.teacher }
                    course.colorKey = draft.colorKey
                    if !draft.colorHex.isEmpty { course.colorHex = draft.colorHex }
                    course.updatedAt = .now
                } else {
                    let created = Course(
                        name: title,
                        teacher: draft.teacher,
                        colorKey: draft.colorKey,
                        colorHex: draft.colorHex
                    )
                    context.insert(created)
                    courseMap[title] = created
                    course = created
                }
                let slot = CourseSlot(
                    weekdays: draft.weekdays.isEmpty ? [1] : draft.weekdays,
                    startPeriod: draft.startPeriod,
                    endPeriod: draft.endPeriod,
                    startWeek: draft.startWeek,
                    endWeek: draft.endWeek,
                    room: draft.room.isEmpty ? draft.location : draft.room,
                    teacher: draft.teacher,
                    course: course
                )
                context.insert(slot)
                continue
            }

            let course = courseMap[draft.courseName]
            let colorHex = draft.colorHex.isEmpty ? colorHex(for: draft.colorKey) : draft.colorHex
            var notes = draft.notes
            if !draft.location.isEmpty {
                notes = notes.isEmpty ? "地点：\(draft.location)" : "地点：\(draft.location)\n\(notes)"
            }

            switch draft.kind {
            case .assignment:
                let assignment = Assignment(
                    title: title,
                    courseName: draft.courseName,
                    dueDate: draft.dueDate,
                    dueMinute: draft.dueMinute,
                    notes: notes,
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
                    endMinute: min(draft.endMinute ?? draft.dueMinute + 90, 23 * 60 + 59),
                    location: draft.location,
                    notes: notes,
                    colorHex: colorHex,
                    course: course
                )
                context.insert(exam)

            case .notice:
                let notice = Notice(
                    title: title,
                    summary: notes,
                    deadlineDate: draft.dueDate,
                    deadlineMinute: draft.dueMinute,
                    urgencyLevel: 2
                )
                context.insert(notice)

            case .schedule:
                let schedule = ScheduleItem(
                    title: title,
                    date: draft.dueDate,
                    startMinute: draft.dueMinute,
                    endMinute: min(draft.endMinute ?? draft.dueMinute + 60, 23 * 60 + 59),
                    location: draft.location,
                    notes: notes,
                    category: .study,
                    colorHex: colorHex
                )
                context.insert(schedule)

            case .course:
                break
            }
        }
        try? context.save()
        toast.show("已导入 \(drafts.count) 条")
        dismiss()
    }

    private func colorHex(for key: String) -> String {
        switch key {
        case "mint": return "#2FBF8F"
        case "violet": return "#7C6CF2"
        case "amber": return "#E8A23A"
        case "coral": return "#E56B6F"
        default: return "#5B8CFF"
        }
    }
}

private enum CourseImportMode {
    case append
    case overwrite
}
