import SwiftUI
import SwiftData

struct QuestionBrowserControls: View {
    @Binding var filter: StudyQuestionFilter
    @Binding var sortKey: StudyQuestionSortKey
    @Binding var sortDescending: Bool
    let onShowFilters: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.lumenInkTertiary)
                TextField("搜索标题、题干、来源或标签", text: $filter.text)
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
                    ForEach(StudyQuestionSortKey.allCases) { key in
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
                        filter = StudyQuestionFilter()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct QuestionFilterSheet: View {
    @Binding var filter: StudyQuestionFilter
    let questions: [StudyQuestion]
    var showsSourceFilter = true

    @Environment(\.dismiss) private var dismiss

    private var sources: [String] {
        StudyQuizTitle.uniqueNames(questions.map(\.source))
    }

    private var tags: [String] {
        StudyQuizTitle.uniqueNames(questions.flatMap(\.tags))
    }

    private var minBinding: Binding<Int?> {
        Binding(
            get: { filter.difficulty?.lowerBound },
            set: { newValue in
                if let newValue {
                    let upper = max(newValue, filter.difficulty?.upperBound ?? 5)
                    filter.difficulty = newValue...upper
                } else {
                    filter.difficulty = nil
                }
            }
        )
    }

    private var maxBinding: Binding<Int?> {
        Binding(
            get: { filter.difficulty?.upperBound },
            set: { newValue in
                if let newValue {
                    let lower = min(filter.difficulty?.lowerBound ?? 1, newValue)
                    filter.difficulty = lower...newValue
                } else {
                    filter.difficulty = nil
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("题型与经典度") {
                    Picker("题型", selection: $filter.type) {
                        Text("全部").tag(Optional<StudyQuestionType>.none)
                        ForEach(StudyQuestionType.allCases) { type in
                            Text(type.label).tag(Optional(type))
                        }
                    }
                    Picker("经典度", selection: $filter.classicLevel) {
                        Text("全部").tag(Optional<StudyClassicLevel>.none)
                        ForEach(StudyClassicLevel.allCases) { level in
                            Text(level.label).tag(Optional(level))
                        }
                    }
                }
                Section("难度") {
                    Picker("最低难度", selection: minBinding) {
                        Text("不限").tag(Optional<Int>.none)
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value)").tag(Optional(value))
                        }
                    }
                    Picker("最高难度", selection: maxBinding) {
                        Text("不限").tag(Optional<Int>.none)
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value)").tag(Optional(value))
                        }
                    }
                }
                Section("来源、标签与状态") {
                    if showsSourceFilter {
                        Picker("来源", selection: $filter.source) {
                            Text("全部").tag("")
                            ForEach(sources, id: \.self) { source in
                                Text(source).tag(source)
                            }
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
                    Picker("作答状态", selection: $filter.status) {
                        ForEach(StudyQuestionStatusFilter.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                }
                Section {
                    Button("清除全部筛选", role: .destructive) {
                        filter = StudyQuestionFilter()
                    }
                }
            }
            .navigationTitle("筛选题目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

struct QuestionFolderEditorView: View {
    let courseName: String
    let source: String
    let parentID: String?
    let folder: StudyQuestionFolder?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var folders: [StudyQuestionFolder]
    @State private var name: String
    @State private var errorMessage: String?

    init(courseName: String, source: String, parentID: String?, folder: StudyQuestionFolder? = nil) {
        self.courseName = courseName
        self.source = source
        self.parentID = parentID
        self.folder = folder
        _name = State(initialValue: folder?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("文件夹名称", text: $name)
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                } footer: {
                    Text("名称 1–60 个字符；同一课程、来源、父文件夹下不能重名。")
                }
            }
            .navigationTitle(folder == nil ? "新建文件夹" : "重命名文件夹")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
        }
    }

    private func save() {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let validation = StudyQuestionFolderService.validationError(
            name: cleaned,
            courseName: courseName,
            source: source,
            parentID: parentID,
            folders: folders,
            excluding: folder?.id
        )
        if let validation {
            errorMessage = validation
            return
        }
        if let folder {
            folder.name = cleaned
            folder.updatedAt = .now
        } else {
            let newFolder = StudyQuestionFolder(
                courseName: courseName,
                source: source,
                parentID: parentID,
                name: cleaned
            )
            context.insert(newFolder)
        }
        try? context.save()
        dismiss()
    }
}

struct QuestionMoveSheet: View {
    let question: StudyQuestion

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StudyQuestionFolder.name) private var folders: [StudyQuestionFolder]

    private var availableFolders: [StudyQuestionFolder] {
        let courseName = question.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        return folders
            .filter {
                $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                    && $0.source == question.source
            }
            .sorted { left, right in
                let leftDepth = StudyQuestionFolderService.depth(of: left.id, in: folders)
                let rightDepth = StudyQuestionFolderService.depth(of: right.id, in: folders)
                if leftDepth != rightDepth { return leftDepth < rightDepth }
                return left.name.localizedCaseInsensitiveCompare(right.name) == .orderedAscending
            }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("目标文件夹") {
                    Button {
                        move(to: nil)
                    } label: {
                        HStack {
                            Label("来源根目录", systemImage: "folder")
                            Spacer()
                            if question.folderID == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.lumenAccent)
                            }
                        }
                    }
                    ForEach(availableFolders) { folder in
                        Button {
                            move(to: folder.id)
                        } label: {
                            HStack {
                                let depth = StudyQuestionFolderService.depth(of: folder.id, in: folders)
                                Label(folder.name, systemImage: "folder")
                                    .padding(.leading, CGFloat(max(depth - 1, 0)) * 14)
                                Spacer()
                                if question.folderID == folder.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.lumenAccent)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("移动到文件夹")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func move(to folderID: String?) {
        question.folderID = folderID
        question.updatedAt = .now
        try? context.save()
        dismiss()
    }
}

struct QuestionFolderMoveSheet: View {
    let folder: StudyQuestionFolder

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StudyQuestionFolder.name) private var folders: [StudyQuestionFolder]
    @State private var errorMessage: String?

    private var availableFolders: [StudyQuestionFolder] {
        let descendants = StudyQuestionFolderService.descendantIDs(of: folder.id, in: folders)
        return folders
            .filter {
                $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                    == folder.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                    && $0.source == folder.source
                    && $0.id != folder.id
                    && !descendants.contains($0.id)
            }
            .sorted { left, right in
                let leftDepth = StudyQuestionFolderService.depth(of: left.id, in: folders)
                let rightDepth = StudyQuestionFolderService.depth(of: right.id, in: folders)
                if leftDepth != rightDepth { return leftDepth < rightDepth }
                return left.name.localizedCaseInsensitiveCompare(right.name) == .orderedAscending
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                }
                Section("移动到") {
                    Button {
                        move(to: nil)
                    } label: {
                        HStack {
                            Label("来源根目录", systemImage: "folder")
                            Spacer()
                            if folder.parentID == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.lumenAccent)
                            }
                        }
                    }
                    ForEach(availableFolders) { target in
                        Button {
                            move(to: target.id)
                        } label: {
                            HStack {
                                let depth = StudyQuestionFolderService.depth(of: target.id, in: folders)
                                Label(target.name, systemImage: "folder")
                                    .padding(.leading, CGFloat(max(depth - 1, 0)) * 14)
                                Spacer()
                                if folder.parentID == target.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.lumenAccent)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("移动文件夹")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func move(to parentID: String?) {
        if let validation = StudyQuestionFolderService.moveValidationError(
            folder: folder,
            toParentID: parentID,
            folders: folders
        ) {
            errorMessage = validation
            return
        }
        folder.parentID = parentID
        folder.updatedAt = .now
        try? context.save()
        dismiss()
    }
}

struct QuestionFolderTile: View {
    let folder: StudyQuestionFolder
    let count: Int
    let colorKey: String
    let courseName: String
    let courseDisplayName: String
    let source: String

    var body: some View {
        NavigationLink(value: Route.questionFolder(
            courseName,
            courseDisplayName,
            source,
            folder.id,
            colorKey
        )) {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent(colorKey))
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.lumenAccentSoft(colorKey))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(folder.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(1)
                    Text("\(count) 道题目")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard(padding: 12)
        }
        .buttonStyle(LumenPressStyle())
        .accessibilityIdentifier("questionbank.folder.\(folder.name)")
    }
}
