import SwiftUI
import SwiftData

enum MistakeReviewSortKey: String, CaseIterable, Identifiable {
    case lastWrong = "最近答错"
    case wrongCount = "错误次数"
    case addedAt = "加入时间"
    case title = "标题"
    case correctCount = "正确次数"

    var id: String { rawValue }
}

struct MistakeReviewFilter: Equatable {
    var text = ""
    var type: StudyQuestionType? = nil
    var status = "all"
    var addedBy = "all"
    var classicLevel: StudyClassicLevel? = nil
    var difficulty: Int? = nil
    var source: String? = nil
    var tag = ""

    var isActive: Bool {
        type != nil
            || status != "all"
            || addedBy != "all"
            || classicLevel != nil
            || difficulty != nil
            || source != nil
            || !tag.isEmpty
    }

    var isFiltering: Bool { isActive || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func matches(mistake: Mistake, question: StudyQuestion?) -> Bool {
        if let type {
            let actual: StudyQuestionType
            if let question {
                actual = question.type
            } else {
                switch mistake.questionType {
                case .choice: actual = .single
                case .fill: actual = .blank
                case .judge: actual = .judge
                case .other: actual = .other
                }
            }
            if actual != type { return false }
        }
        switch status {
        case "due":
            if mistake.masteredAt != nil { return false }
        case "mastered":
            if mistake.masteredAt == nil { return false }
        default:
            break
        }
        if addedBy != "all" {
            let raw = mistake.addedByRaw
            let manualFromBank = addedBy == "manual" && raw == "from-question-bank"
            if raw != addedBy, !manualFromBank {
                let legacySelfTest = addedBy == "self-test"
                    && raw == "legacy"
                    && !mistake.sourceSessionIDs.isEmpty
                if !legacySelfTest { return false }
            }
        }
        if let classicLevel {
            guard let question, question.classicLevel == classicLevel else { return false }
        }
        if let difficulty {
            guard let question, question.difficulty == difficulty else { return false }
        }
        if let source {
            guard let question, question.source == source else { return false }
        }
        if !tag.isEmpty {
            guard let question, question.tags.contains(tag) else { return false }
        }
        let needle = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !needle.isEmpty {
            var parts: [String] = [
                mistake.stem,
                mistake.effectiveCourseName,
                mistake.answer,
                mistake.note,
                mistake.errorAnalysis,
            ]
            parts.append(contentsOf: mistake.errorTags)
            if let question {
                parts.append(contentsOf: [
                    question.displayTitle,
                    question.stem,
                    question.source,
                    question.courseName,
                ])
                parts.append(contentsOf: question.tags)
            }
            if !parts.joined(separator: "\n").localizedCaseInsensitiveContains(needle) {
                return false
            }
        }
        return true
    }
}

enum MistakeReviewLabels {
    static func addedBy(_ raw: String) -> String {
        switch raw {
        case "self-test": return "自测自动"
        case "settlement": return "自测手动"
        case "manual", "from-question-bank": return "手动添加"
        case "ai-import": return "AI 导入"
        case "mistake-review": return "错题复习"
        case "legacy": return "旧记录"
        default: return raw
        }
    }
}

struct MistakeCourseGroup: Identifiable {
    let courseName: String
    let displayName: String
    let colorKey: String
    let teacher: String
    let mistakes: [Mistake]
    let course: Course?

    var id: String { courseName }

    var dueCount: Int {
        mistakes.filter { $0.masteredAt == nil }.count
    }
}

struct MistakeSourceGroup: Identifiable {
    let source: String
    let mistakes: [Mistake]
    var id: String { source }
}

struct MistakeCourseView: View {
    let courseName: String
    let displayName: String
    let colorKey: String
    let teacher: String

    @Query(sort: \Mistake.createdAt, order: .reverse) private var mistakes: [Mistake]
    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]

    @State private var filter = MistakeReviewFilter()
    @State private var sortKey: MistakeReviewSortKey = .lastWrong
    @State private var sortDescending = true
    @State private var showFilters = false
    @State private var showReviewSetup = false
    @State private var showAddFromBank = false

    private var scopedMistakes: [Mistake] {
        mistakes.filter {
            $0.effectiveCourseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
        }
    }

    private var questionByID: [String: StudyQuestion] {
        var result: [String: StudyQuestion] = [:]
        for question in questions where result[question.id] == nil {
            result[question.id] = question
        }
        return result
    }

    private var questionByKey: [String: StudyQuestion] {
        var result: [String: StudyQuestion] = [:]
        for question in questions {
            let key = "\(question.courseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(question.stem.trimmingCharacters(in: .whitespacesAndNewlines))"
            if result[key] == nil { result[key] = question }
        }
        return result
    }

    private var linkedQuestions: [String: StudyQuestion] {
        let byID = questionByID
        let byKey = questionByKey
        var result: [String: StudyQuestion] = [:]
        for mistake in scopedMistakes {
            if let id = mistake.questionID, let question = byID[id] {
                result[mistake.id] = question
                continue
            }
            let key = "\(mistake.courseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(mistake.stem.trimmingCharacters(in: .whitespacesAndNewlines))"
            if let question = byKey[key] { result[mistake.id] = question }
        }
        return result
    }

    private var linkedQuestionList: [StudyQuestion] {
        var seen = Set<String>()
        var result: [StudyQuestion] = []
        for mistake in scopedMistakes {
            if let question = linkedQuestions[mistake.id], seen.insert(question.id).inserted {
                result.append(question)
            }
        }
        return result
    }

    private var filteredSorted: [Mistake] {
        let linked = linkedQuestions
        let filtered = scopedMistakes.filter { filter.matches(mistake: $0, question: linked[$0.id]) }
        return sorted(filtered, linked: linked)
    }

    private var sourceGroups: [MistakeSourceGroup] {
        let linked = linkedQuestions
        let grouped = Dictionary(grouping: filteredSorted) { mistake in
            linked[mistake.id]?.source ?? ""
        }
        return grouped
            .map { MistakeSourceGroup(source: $0.key, mistakes: $0.value) }
            .sorted { left, right in
                if left.source.isEmpty { return false }
                if right.source.isEmpty { return true }
                return left.source.localizedCaseInsensitiveCompare(right.source) == .orderedAscending
            }
    }

    private var color: Color {
        Color.lumenAccent(colorKey)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                header
                MistakeBrowserControls(
                    filter: $filter,
                    sortKey: $sortKey,
                    sortDescending: $sortDescending,
                    onShowFilters: { showFilters = true }
                )
                if filteredSorted.isEmpty {
                    LumenEmptyState(
                        title: scopedMistakes.isEmpty ? "这门课程还没有错题" : "没有匹配的错题",
                        message: scopedMistakes.isEmpty
                            ? "可以从题库添加，或完成自测后自动收录。"
                            : "换个关键词或筛选条件试试。",
                        systemImage: "exclamationmark.bubble"
                    )
                    .lumenCard()
                } else {
                    ForEach(sourceGroups) { group in
                        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                            HStack {
                                Text(group.source.isEmpty ? "未填写来源" : group.source)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                Spacer()
                                Text("\(group.mistakes.count) 题")
                                    .font(.caption)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                            ForEach(group.mistakes) { mistake in
                                NavigationLink(value: Route.mistakeDetail(mistake.id)) {
                                    MistakeCard(mistake: mistake)
                                }
                                .buttonStyle(LumenPressStyle())
                                .accessibilityIdentifier("mistake.card")
                            }
                        }
                    }
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 110)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showReviewSetup = true
                } label: {
                    Label("开始复习", systemImage: "play.fill")
                }
                .disabled(scopedMistakes.isEmpty)
                Button {
                    showAddFromBank = true
                } label: {
                    Label("从题库添加", systemImage: "plus.square.on.square")
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            MistakeFilterSheet(filter: $filter, questions: linkedQuestionList)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showReviewSetup) {
            MistakeReviewSetupView(lockedCourseName: courseName)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showAddFromBank) {
            MistakeAddFromBankView(lockedCourseName: courseName)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            QuestionBreadcrumb(items: ["错题本", displayName])
            HStack(spacing: 12) {
                Text(String(displayName.prefix(1)))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(color)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(displayName)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Text(metaText)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
            }
        }
        .lumenCard(padding: 12)
    }

    private var metaText: String {
        var parts: [String] = []
        if !teacher.isEmpty { parts.append(teacher) }
        parts.append("\(scopedMistakes.count) 道错题")
        let due = scopedMistakes.filter { $0.masteredAt == nil }.count
        if due > 0 { parts.append("\(due) 道待复习") }
        return parts.joined(separator: " · ")
    }

    private func sorted(_ input: [Mistake], linked: [String: StudyQuestion]) -> [Mistake] {
        input.sorted { left, right in
            let leftQuestion = linked[left.id]
            let rightQuestion = linked[right.id]
            let comparison: Int
            switch sortKey {
            case .lastWrong:
                comparison = compareDates(left.lastWrongAt ?? left.createdAt, right.lastWrongAt ?? right.createdAt)
            case .wrongCount:
                comparison = compareNumbers(wrongCount(left), wrongCount(right))
            case .addedAt:
                comparison = compareDates(left.createdAt, right.createdAt)
            case .title:
                comparison = compareStrings(
                    title(left, question: leftQuestion),
                    title(right, question: rightQuestion)
                )
            case .correctCount:
                comparison = compareNumbers(left.correctCount, right.correctCount)
            }
            if comparison != 0 { return sortDescending ? comparison > 0 : comparison < 0 }
            let titleComparison = title(left, question: leftQuestion)
                .localizedCaseInsensitiveCompare(title(right, question: rightQuestion))
            if titleComparison != .orderedSame {
                return sortDescending
                    ? titleComparison == .orderedDescending
                    : titleComparison == .orderedAscending
            }
            return left.id < right.id
        }
    }

    private func compareDates(_ left: Date, _ right: Date) -> Int {
        if left == right { return 0 }
        return left > right ? 1 : -1
    }

    private func compareNumbers(_ left: Int, _ right: Int) -> Int {
        if left == right { return 0 }
        return left > right ? 1 : -1
    }

    private func compareStrings(_ left: String, _ right: String) -> Int {
        switch left.localizedCaseInsensitiveCompare(right) {
        case .orderedAscending: return -1
        case .orderedDescending: return 1
        case .orderedSame: return 0
        }
    }

    private func wrongCount(_ mistake: Mistake) -> Int {
        max(mistake.wrongCount, mistake.reviewCount - mistake.correctCount)
    }

    private func title(_ mistake: Mistake, question: StudyQuestion?) -> String {
        let title = question?.displayTitle ?? mistake.stem
        return title.isEmpty ? mistake.stem : title
    }
}

struct MistakeBrowserControls: View {
    @Binding var filter: MistakeReviewFilter
    @Binding var sortKey: MistakeReviewSortKey
    @Binding var sortDescending: Bool
    let onShowFilters: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.lumenInkTertiary)
                TextField("搜索标题、题干、来源、标签、错因", text: $filter.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !filter.text.isEmpty {
                    Button {
                        filter.text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurface))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
            HStack(spacing: 10) {
                Menu {
                    ForEach(MistakeReviewSortKey.allCases) { key in
                        Button {
                            sortKey = key
                        } label: {
                            Label(key.rawValue, systemImage: sortKey == key ? "checkmark" : "circle")
                        }
                    }
                    Divider()
                    Button {
                        sortDescending.toggle()
                    } label: {
                        Label(sortDescending ? "改为正序" : "改为倒序", systemImage: sortDescending ? "arrow.up" : "arrow.down")
                    }
                } label: {
                    Label("\(sortKey.rawValue)\(sortDescending ? " ↓" : " ↑")", systemImage: "arrow.up.arrow.down")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color.lumenAccent)
                Button {
                    onShowFilters()
                } label: {
                    Label(filter.isActive ? "已筛选" : "筛选", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(filter.isActive ? Color.lumenCoral : Color.lumenAccent)
                if filter.isActive {
                    Button("清除") {
                        filter = MistakeReviewFilter()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct MistakeFilterSheet: View {
    @Binding var filter: MistakeReviewFilter
    let questions: [StudyQuestion]

    @Environment(\.dismiss) private var dismiss

    private var sources: [String] {
        StudyQuizTitle.uniqueNames(questions.map(\.source))
    }

    private var tags: [String] {
        StudyQuizTitle.uniqueNames(questions.flatMap(\.tags))
    }

    private var sourceValues: [String?] {
        [nil, ""] + sources.map { Optional($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("题型与来源") {
                    Picker("题型", selection: $filter.type) {
                        Text("全部").tag(Optional<StudyQuestionType>.none)
                        ForEach(StudyQuestionType.allCases) { type in
                            Text(type.label).tag(Optional(type))
                        }
                    }
                    Picker("状态", selection: $filter.status) {
                        Text("全部").tag("all")
                        Text("待复习").tag("due")
                        Text("已掌握").tag("mastered")
                    }
                    Picker("添加来源", selection: $filter.addedBy) {
                        Text("全部").tag("all")
                        Text("自测自动").tag("self-test")
                        Text("自测手动").tag("settlement")
                        Text("手动添加").tag("manual")
                        Text("AI 导入").tag("ai-import")
                        Text("错题复习").tag("mistake-review")
                        Text("旧记录").tag("legacy")
                    }
                    Picker("来源", selection: $filter.source) {
                        ForEach(sourceValues.indices, id: \.self) { index in
                            Text(sourceLabel(for: sourceValues[index])).tag(sourceValues[index])
                        }
                    }
                    if tags.isEmpty {
                        Text("暂无标签")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    } else {
                        Picker("标签", selection: $filter.tag) {
                            Text("全部").tag("")
                            ForEach(tags, id: \.self) { tag in
                                Text(tag).tag(tag)
                            }
                        }
                    }
                }
                Section("难度与经典度") {
                    Picker("经典度", selection: $filter.classicLevel) {
                        Text("全部").tag(Optional<StudyClassicLevel>.none)
                        ForEach(StudyClassicLevel.allCases) { level in
                            Text(level.label).tag(Optional(level))
                        }
                    }
                    Picker("难度", selection: $filter.difficulty) {
                        Text("全部").tag(Optional<Int>.none)
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value)").tag(Optional(value))
                        }
                    }
                }
                Section {
                    Button("清除全部筛选", role: .destructive) {
                        filter = MistakeReviewFilter()
                    }
                }
            }
            .navigationTitle("筛选错题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func sourceLabel(for source: String?) -> String {
        guard let source else { return "全部来源" }
        return source.isEmpty ? "未填写来源" : source
    }
}
