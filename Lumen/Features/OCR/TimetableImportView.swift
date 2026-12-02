import SwiftUI
import SwiftData
import PhotosUI
import UIKit

// MARK: - Whole timetable import

struct TimetableDraft: Identifiable {
    let id = UUID()
    var courseName: String
    var teacher: String = ""
    var room: String = ""
    var weekdays: Set<Int>
    var startPeriod: Int
    var endPeriod: Int
    var startWeek: Int = 1
    var endWeek: Int = 16
}

struct TimetableImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Course.name) private var courses: [Course]

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var drafts: [TimetableDraft] = []
    @State private var busy = false
    @State private var ocrText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                pickerCard
                if drafts.isEmpty {
                    LumenEmptyState(
                        title: "还没有课表条目",
                        message: "选择整张课表截图，本机 OCR 会尝试识别课程、星期、节次和周次。识别后可以逐条修改。",
                        systemImage: "tablecells"
                    )
                    .lumenCard()
                    if !ocrText.isEmpty {
                        Text(ocrText)
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lumenCard()
                    }
                } else {
                    HStack {
                        Text("识别结果").font(.headline)
                        Spacer()
                        Text("\(drafts.count) 条").font(.caption).foregroundStyle(Color.lumenInkSecondary)
                    }
                    ForEach($drafts) { $draft in
                        draftCard($draft)
                    }
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 150)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("识别整张课表")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .disabled(drafts.isEmpty || busy)
            }
        }
        .overlay {
            if busy {
                ProgressView("本地识别中…")
                    .padding(LumenSpacing.xl)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var pickerCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("整张课表")
                .font(.headline)
            Text("会尝试从 OCR 文本中提取：课程名、星期、节次、周次、教室、教师。复杂排版可能需要手动修正。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .images) {
                Label("选择课表截图", systemImage: "photo.on.rectangle.angled")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Capsule().fill(Color.lumenAccentSoft))
                    .foregroundStyle(Color.lumenAccent)
            }
            .onChange(of: pickerItems) { _, items in
                recognize(items)
            }
        }
        .lumenCard()
    }

    private func draftCard(_ draft: Binding<TimetableDraft>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("课程名", text: draft.courseName)
                    .font(.headline)
                Button(role: .destructive) {
                    drafts.removeAll { $0.id == draft.wrappedValue.id }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
            }
            HStack {
                TextField("教师", text: draft.teacher)
                TextField("教室", text: draft.room)
            }
            .font(.subheadline)
            HStack(spacing: 10) {
                Stepper("开始 \(draft.wrappedValue.startPeriod)", value: draft.startPeriod, in: 1...12)
                Stepper("结束 \(draft.wrappedValue.endPeriod)", value: draft.endPeriod, in: 1...12)
            }
            .font(.caption)
            HStack(spacing: 10) {
                Stepper("第 \(draft.wrappedValue.startWeek) 周", value: draft.startWeek, in: 1...30)
                Stepper("至 \(draft.wrappedValue.endWeek) 周", value: draft.endWeek, in: 1...30)
            }
            .font(.caption)
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { day in
                    Button {
                        if draft.wrappedValue.weekdays.contains(day) {
                            draft.wrappedValue.weekdays.remove(day)
                        } else {
                            draft.wrappedValue.weekdays.insert(day)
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
        }
        .lumenCard()
    }

    private func recognize(_ items: [PhotosPickerItem]) {
        guard let item = items.first else { return }
        busy = true
        Task {
            defer { busy = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                toast.show("无法读取图片")
                return
            }
            do {
                let lines = try await OCRService.recognizeLines(in: image)
                ocrText = OCRService.orderedText(lines)
                drafts = TimetableExtractor.drafts(fromText: ocrText)
                pickerItems = []
                toast.show(drafts.isEmpty ? "没有识别到课表条目，可查看下方 OCR 文本" : "识别到 \(drafts.count) 个时段")
            } catch {
                toast.show("没有识别到文字")
            }
        }
    }

    private func save() {
        guard !drafts.isEmpty else { return }
        let colors = ["blue", "mint", "violet", "amber", "coral"]
        var created: [String: Course] = [:]
        for course in courses { created[course.name] = course }

        for (index, draft) in drafts.enumerated() {
            let name = draft.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !draft.weekdays.isEmpty, draft.endPeriod >= draft.startPeriod else { continue }
            let course: Course
            if let existing = created[name] {
                course = existing
            } else {
                let newCourse = Course(
                    name: name,
                    teacher: draft.teacher,
                    colorKey: colors[index % colors.count]
                )
                context.insert(newCourse)
                created[name] = newCourse
                course = newCourse
            }
            let slot = CourseSlot(
                weekdays: draft.weekdays.sorted(),
                startPeriod: draft.startPeriod,
                endPeriod: draft.endPeriod,
                startWeek: draft.startWeek,
                endWeek: draft.endWeek,
                room: draft.room,
                teacher: draft.teacher,
                course: course
            )
            context.insert(slot)
        }
        try? context.save()
        toast.show("课表已导入")
        dismiss()
    }
}

// MARK: - Heuristic timetable extractor

enum TimetableExtractor {
    private static let weekdays = ["一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7]

    static func drafts(fromText text: String) -> [TimetableDraft] {
        var result: [TimetableDraft] = []
        var seen: Set<String> = []

        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let weekday = weekday(in: line) else { continue }

            let periods = periodRange(in: line) ?? (1, 2)
            let weeks = weekRange(in: line)
            let room = room(in: line)
            let teacher = teacher(in: line)
            var name = line
            for token in ["周一", "周二", "周三", "周四", "周五", "周六", "周日", "周天",
                          "星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日", "星期天"] {
                name = name.replacingOccurrences(of: token, with: " ")
            }
            name = name.replacingOccurrences(of: #"第?\s*\d{1,2}\s*[-~至]\s*\d{1,2}\s*节"#, with: " ", options: .regularExpression)
            name = name.replacingOccurrences(of: #"\d{1,2}\s*[-~]\s*\d{1,2}\s*周"#, with: " ", options: .regularExpression)
            name = name.replacingOccurrences(of: room, with: " ")
            name = name.replacingOccurrences(of: teacher, with: " ")
            name = name.replacingOccurrences(of: #"[|｜,，;；]"#, with: " ", options: .regularExpression)
            name = name.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if name.count > 14 {
                name = String(name.prefix(14))
            }
            guard !name.isEmpty else { continue }

            let key = "\(name)-\(weekday)-\(periods.0)-\(periods.1)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(
                TimetableDraft(
                    courseName: name,
                    teacher: teacher,
                    room: room,
                    weekdays: [weekday],
                    startPeriod: periods.0,
                    endPeriod: periods.1,
                    startWeek: weeks.0,
                    endWeek: weeks.1
                )
            )
        }
        return result
    }

    private static func weekday(in text: String) -> Int? {
        for (token, day) in weekdays {
            if text.contains("周\(token)") || text.contains("星期\(token)") {
                return day
            }
        }
        return nil
    }

    private static func periodRange(in text: String) -> (Int, Int)? {
        guard let match = text.range(of: #"第?\s*(\d{1,2})\s*[-~至]\s*(\d{1,2})\s*节"#, options: .regularExpression) else { return nil }
        let value = String(text[match])
        let numbers = value.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard numbers.count >= 2 else { return nil }
        return (numbers[0], numbers[1])
    }

    private static func weekRange(in text: String) -> (Int, Int) {
        guard let match = text.range(of: #"(\d{1,2})\s*[-~]\s*(\d{1,2})\s*周"#, options: .regularExpression) else {
            return (1, 16)
        }
        let numbers = String(text[match]).components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard numbers.count >= 2 else { return (1, 16) }
        return (numbers[0], numbers[1])
    }

    private static func room(in text: String) -> String {
        if let match = text.range(of: #"(?:教|实验|综合|图书|文|理)[^\s]{0,8}\d{2,4}|[A-Za-z]\d{3,4}"#, options: .regularExpression) {
            return String(text[match])
        }
        return ""
    }

    private static func teacher(in text: String) -> String {
        if let match = text.range(of: #"[\p{Han}]{2,4}(?:老师|教师)"#, options: .regularExpression) {
            return String(text[match]).replacingOccurrences(of: "老师", with: "").replacingOccurrences(of: "教师", with: "")
        }
        return ""
    }
}
