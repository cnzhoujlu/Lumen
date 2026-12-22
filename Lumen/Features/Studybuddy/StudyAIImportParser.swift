import Foundation
import SwiftData

struct StudyFlashcardDraft: Identifiable {
    let id: String
    let card: MagicCard
    let warnings: [String]

    init(card: MagicCard, warnings: [String]) {
        self.id = card.id
        self.card = card
        self.warnings = warnings
    }
}

struct StudyFlashcardImportResult {
    var drafts: [StudyFlashcardDraft]
    var warnings: [String]
}

struct StudyMistakeDraft {
    var userAnswer = ""
    var errorTags: [String] = []
    var errorAnalysis = ""
    var wrongAt: Date?
}

struct StudyQuizQuestionDraft: Identifiable {
    let id: String
    let question: StudyQuestion
    let mistake: StudyMistakeDraft?
    let warnings: [String]

    init(question: StudyQuestion, mistake: StudyMistakeDraft?, warnings: [String]) {
        self.id = question.id
        self.question = question
        self.mistake = mistake
        self.warnings = warnings
    }
}

struct StudyQuizImportResult {
    var drafts: [StudyQuizQuestionDraft]
    var warnings: [String]
    var forMistakes: Bool
}

enum StudyAIImportParser {
    private struct Payload {
        let manifest: [String: Any]
        let files: [String: Data]
    }

    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg"]
    private static let attachmentExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "pdf", "doc", "docx", "md", "markdown", "txt",
    ]
    private static let coverPresets = Set(StudyAIOptions.coverPresetNames.keys)

    // MARK: Flashcard bundle

    static func parseFlashcards(data: Data) throws -> StudyFlashcardImportResult {
        let payload = try loadPayload(data: data)
        let manifest = payload.manifest
        let format = string(manifest["format"])
        if !format.isEmpty, format != "studybuddyf" {
            throw StudyBuddyArchiveError.message("manifest.json 的 format 必须是 \"studybuddyf\"")
        }
        if let version = int(manifest["formatVersion"]), version != 1 {
            throw StudyBuddyArchiveError.message("不支持的 .studybuddyf 格式版本：\(version)（仅支持 1）")
        }
        guard let rawCards = manifest["cards"] as? [[String: Any]], !rawCards.isEmpty else {
            throw StudyBuddyArchiveError.message("manifest.json 的 cards 必须是非空数组")
        }
        guard rawCards.count <= 5000 else {
            throw StudyBuddyArchiveError.message("闪卡数量超过上限（最多 5000 张）")
        }
        let defaultCourse = string(manifest["defaultCourse"]).trimmingCharacters(in: .whitespacesAndNewlines)
        var warnings: [String] = []
        var drafts: [StudyFlashcardDraft] = []

        for (index, raw) in rawCards.enumerated() {
            let label = "第 \(index + 1) 张闪卡"
            var localWarnings: [String] = []
            let title = string(raw["title"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else {
                warnings.append("\(label)缺少 title，已跳过")
                continue
            }
            let content = string(raw["content"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !content.isEmpty else {
                warnings.append("\(label)缺少 content，已跳过")
                continue
            }
            let summary = string(raw["summary"]).trimmingCharacters(in: .whitespacesAndNewlines)
            var course = string(raw["course"]).trimmingCharacters(in: .whitespacesAndNewlines)
            if course.isEmpty {
                course = string(raw["courseName"]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if course.isEmpty { course = defaultCourse }
            if course.isEmpty {
                localWarnings.append("\(label)没有填写课程")
            }

            var backgroundKind = "gradient"
            var backgroundValue = "blue"
            var backgroundImageName = ""
            var backgroundSVG = ""
            if let preset = string(raw["coverPreset"]).lowercased().trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                if coverPresets.contains(preset) {
                    backgroundKind = "preset"
                    backgroundValue = preset
                } else {
                    localWarnings.append("\(label)的 coverPreset 无效，已忽略")
                }
            }
            if let rawCover = string(raw["coverImage"]).nilIfEmpty {
                let path = normalizedAssetPath(rawCover)
                if let path, let asset = payload.files[path] {
                    let ext = (path as NSString).pathExtension.lowercased()
                    if ext == "svg" {
                        if let svg = String(data: asset, encoding: .utf8), !svg.isEmpty {
                            backgroundKind = "svg"
                            backgroundValue = "custom"
                            backgroundSVG = svg
                            backgroundImageName = ""
                        } else {
                            localWarnings.append("\(label)的 SVG 封面无法读取")
                        }
                    } else if imageExtensions.contains(ext) {
                        if let saved = LumenFiles.saveMagicFile(data: asset, preferredName: path) {
                            backgroundKind = "image"
                            backgroundValue = "custom"
                            backgroundImageName = saved
                            backgroundSVG = ""
                        } else {
                            localWarnings.append("\(label)的封面图片保存失败")
                        }
                    } else {
                        localWarnings.append("\(label)的 coverImage 类型不受支持")
                    }
                } else {
                    localWarnings.append("\(label)的 coverImage 在压缩包中不存在")
                }
            }

            var attachmentNames: [String] = []
            if let attachments = raw["attachments"] as? [[String: Any]] {
                for (attachmentIndex, attachment) in attachments.enumerated() {
                    guard let pathText = string(attachment["path"]).nilIfEmpty,
                          let path = normalizedAssetPath(pathText) else {
                        localWarnings.append("\(label)的附件路径无效")
                        continue
                    }
                    let ext = (path as NSString).pathExtension.lowercased()
                    guard attachmentExtensions.contains(ext) else {
                        localWarnings.append("\(label)的附件类型不受支持：\(path)")
                        continue
                    }
                    guard let asset = payload.files[path] else {
                        localWarnings.append("\(label)的附件不存在：\(path)")
                        continue
                    }
                    let displayName = string(attachment["name"]).nilIfEmpty ?? (path as NSString).lastPathComponent
                    let preferredName = (displayName as NSString).pathExtension.isEmpty
                        ? "\(displayName).\(ext)"
                        : displayName
                    if let saved = LumenFiles.saveMagicFile(data: asset, preferredName: preferredName) {
                        attachmentNames.append(saved)
                    } else {
                        localWarnings.append("\(label)的附件保存失败：\(displayName)")
                    }
                    if attachmentIndex >= 39 { break }
                }
            }

            let importance = min(max(int(raw["importance"]) ?? 5, 1), 10)
            let reviewIndex = min(max(int(raw["reviewIndex"]) ?? 5, 1), 20)
            let legacyQuizQuestions = legacyQuestions(from: raw["questions"])
            let card = MagicCard(
                title: title,
                summary: summary,
                content: content,
                courseName: course,
                tags: stringArray(raw["tags"]),
                importance: importance,
                reviewIndex: reviewIndex,
                backgroundKind: backgroundKind,
                backgroundValue: backgroundValue,
                backgroundImageName: backgroundImageName,
                backgroundSVG: backgroundSVG,
                attachmentNames: attachmentNames,
                questionsJSON: encodeQuestions(legacyQuizQuestions)
            )
            drafts.append(StudyFlashcardDraft(card: card, warnings: localWarnings))
        }

        guard !drafts.isEmpty else {
            throw StudyBuddyArchiveError.message("没有可导入的闪卡")
        }
        return StudyFlashcardImportResult(drafts: drafts, warnings: warnings)
    }

    // MARK: Question / mistake bundle

    static func parseQuiz(data: Data, target: StudyAITarget) throws -> StudyQuizImportResult {
        let payload = try loadPayload(data: data)
        let manifest = payload.manifest
        let format = string(manifest["format"])
        if !format.isEmpty, format != "studybuddyq" {
            throw StudyBuddyArchiveError.message("manifest.json 的 format 必须是 \"studybuddyq\"")
        }
        if let version = int(manifest["formatVersion"]), version != 1 {
            throw StudyBuddyArchiveError.message("不支持的 .studybuddyq 格式版本：\(version)（仅支持 1）")
        }
        guard let rawQuestions = manifest["questions"] as? [[String: Any]], !rawQuestions.isEmpty else {
            throw StudyBuddyArchiveError.message("manifest.json 的 questions 必须是非空数组")
        }
        guard rawQuestions.count <= 5000 else {
            throw StudyBuddyArchiveError.message("题目数量超过上限（最多 5000 题）")
        }
        let forMistakes = bool(manifest["forMistakes"]) ?? false
        if target == .mistakes, !forMistakes {
            throw StudyBuddyArchiveError.message("这份文件不是错题包（缺少 forMistakes: true），请改用题库 Prompt 生成或重新生成错题包。")
        }
        let defaultCourse = string(manifest["defaultCourse"]).trimmingCharacters(in: .whitespacesAndNewlines)
        var warnings: [String] = []
        if forMistakes, target == .questions {
            warnings.append("这份文件标记为错题包；当前导入目标是题库，错题信息不会写入错题本。")
        }
        var drafts: [StudyQuizQuestionDraft] = []

        for (index, raw) in rawQuestions.enumerated() {
            let label = "第 \(index + 1) 题"
            var localWarnings: [String] = []
            var imageFileNames: [String] = []
            var attachmentNames: [String] = []
            guard let typeValue = string(raw["type"]).nilIfEmpty,
                  let type = StudyQuestionType(rawValue: typeValue) else {
                warnings.append("\(label)的 type 无效，已跳过")
                continue
            }
            var stem = string(raw["stem"]).trimmingCharacters(in: .whitespacesAndNewlines)
            stem = importImages(
                in: stem,
                payloadFiles: payload.files,
                label: label,
                imageFileNames: &imageFileNames,
                warnings: &localWarnings
            )
            guard !stem.isEmpty else {
                warnings.append("\(label)缺少 stem，已跳过")
                continue
            }
            var title = string(raw["title"]).trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty {
                title = String(stem.components(separatedBy: .newlines).first?.prefix(80) ?? "")
            }
            var course = string(raw["course"]).trimmingCharacters(in: .whitespacesAndNewlines)
            if course.isEmpty { course = defaultCourse }
            if course.isEmpty {
                localWarnings.append("\(label)没有填写课程")
            }

            var options: [String] = []
            var answerText = string(raw["answer"])
            answerText = importImages(
                in: answerText,
                payloadFiles: payload.files,
                label: label,
                imageFileNames: &imageFileNames,
                warnings: &localWarnings
            )
            var answerBoolean: Bool?
            var blanks: [String] = []
            var blankGroups: [[String]] = []
            var answerLetters = ""
            if type.isChoice {
                guard let rawOptions = raw["options"] as? [[String: Any]], rawOptions.count >= 2 else {
                    warnings.append("\(label)缺少至少两个选项，已跳过")
                    continue
                }
                var correctCount = 0
                for (optionIndex, option) in rawOptions.enumerated() {
                    var content = string(option["content"]).trimmingCharacters(in: .whitespacesAndNewlines)
                    content = importImages(
                        in: content,
                        payloadFiles: payload.files,
                        label: label,
                        imageFileNames: &imageFileNames,
                        warnings: &localWarnings
                    )
                    content = content.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !content.isEmpty else {
                        localWarnings.append("\(label)第 \(optionIndex + 1) 个选项为空")
                        continue
                    }
                    options.append(content)
                    if bool(option["correct"]) == true {
                        answerLetters.append(optionLetter(optionIndex))
                        correctCount += 1
                    }
                    if optionIndex >= 99 { break }
                }
                guard (type == .single ? correctCount == 1 : correctCount >= 1) else {
                    warnings.append("\(label)的正确选项数量不合法，已跳过")
                    continue
                }
                answerText = answerLetters
            } else if type == .judge {
                guard let value = bool(raw["answerBoolean"]) else {
                    warnings.append("\(label)缺少 answerBoolean，已跳过")
                    continue
                }
                answerBoolean = value
                answerText = value ? "正确" : "错误"
            } else {
                if type == .blank {
                    blankGroups = parseBlankGroups(raw["blanks"])
                    blanks = blankGroups.flatMap { $0 }
                    if blanks.isEmpty, !answerText.isEmpty {
                        blanks = [answerText]
                        blankGroups = [[answerText]]
                        localWarnings.append("\(label)缺少 blanks，已使用 answer 作为可接受答案")
                    }
                }
                guard !answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    warnings.append("\(label)缺少 answer，已跳过")
                    continue
                }
            }

            var analysis = string(raw["analysis"])
            analysis = importImages(
                in: analysis,
                payloadFiles: payload.files,
                label: label,
                imageFileNames: &imageFileNames,
                warnings: &localWarnings
            )
            var hint = string(raw["hint"])
            hint = importImages(
                in: hint,
                payloadFiles: payload.files,
                label: label,
                imageFileNames: &imageFileNames,
                warnings: &localWarnings
            )
            let source = string(raw["source"])
            let classicLevel = StudyClassicLevel(rawValue: string(raw["classicLevel"])) ?? .normal
            let difficulty = int(raw["difficulty"]).map { min(max($0, 1), 5) }
            let reviewIndexValue = min(max(double(raw["reviewIndex"]) ?? 1, 1), 1_000_000_000)
            let score = double(raw["score"])
            let tags = stringArray(raw["tags"])
            let answerSource = string(raw["answerSource"])
            let answerConfidence = string(raw["answerConfidence"])
            let reviewNote = string(raw["reviewNote"])
            let needsReview = (bool(raw["needsReview"]) ?? false) || answerConfidence == "low"
            let flashcardIDs = parseFlashcardRefs(raw["flashcards"])

            importAttachments(
                from: raw["attachments"],
                payloadFiles: payload.files,
                label: label,
                attachmentNames: &attachmentNames,
                warnings: &localWarnings
            )
            importRawImageList(
                raw["images"],
                payloadFiles: payload.files,
                label: label,
                imageFileNames: &imageFileNames,
                warnings: &localWarnings
            )

            let mistake = parseMistake(raw["mistake"])
            if target == .mistakes, mistake == nil {
                localWarnings.append("\(label)缺少 mistake 字段，已使用空错题档案")
            }
            let question = StudyQuestion(
                courseName: course,
                title: title,
                type: type,
                stem: stem,
                options: options,
                answer: answerText,
                answerBoolean: answerBoolean,
                blanks: blanks,
                blankGroups: blankGroups,
                analysis: analysis,
                hint: hint,
                source: source,
                classicLevel: classicLevel,
                difficulty: difficulty,
                reviewIndex: max(Int(reviewIndexValue.rounded()), 1),
                reviewIndexDecimal: reviewIndexValue,
                score: score,
                tags: tags,
                needsReview: needsReview,
                answerSourceRaw: answerSource.isEmpty ? "unknown" : answerSource,
                answerConfidenceRaw: answerConfidence.isEmpty ? "medium" : answerConfidence,
                reviewNote: reviewNote,
                flashcardIDs: flashcardIDs,
                attachmentNames: attachmentNames,
                imageFileNames: imageFileNames
            )
            drafts.append(StudyQuizQuestionDraft(question: question, mistake: mistake, warnings: localWarnings))
        }

        guard !drafts.isEmpty else {
            throw StudyBuddyArchiveError.message("没有可导入的题目")
        }
        return StudyQuizImportResult(drafts: drafts, warnings: warnings, forMistakes: forMistakes)
    }

    // MARK: Import into SwiftData

    @MainActor
    static func importCards(_ drafts: [StudyFlashcardDraft], selected: Set<String>, context: ModelContext) -> Int {
        var count = 0
        let existingCourses = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        var courseNames = Set(existingCourses.map { $0.name.lowercased() })
        for draft in drafts where selected.contains(draft.id) {
            let courseName = draft.card.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !courseName.isEmpty, !courseNames.contains(courseName.lowercased()) {
                context.insert(Course(name: courseName))
                courseNames.insert(courseName.lowercased())
            }
            context.insert(draft.card)
            count += 1
        }
        if count > 0 { try? context.save() }
        return count
    }

    @MainActor
    static func importQuestions(
        _ drafts: [StudyQuizQuestionDraft],
        selected: Set<String>,
        target: StudyAITarget,
        context: ModelContext
    ) -> (questions: Int, mistakes: Int) {
        let existingQuestions = (try? context.fetch(FetchDescriptor<StudyQuestion>())) ?? []
        var questionByKey: [String: StudyQuestion] = [:]
        for question in existingQuestions {
            let key = questionKey(stem: question.stem, course: question.courseName)
            if questionByKey[key] == nil { questionByKey[key] = question }
        }
        let existingMistakes = (try? context.fetch(FetchDescriptor<Mistake>())) ?? []
        var mistakeByKey: [String: Mistake] = [:]
        for mistake in existingMistakes {
            let key = questionKey(stem: mistake.stem, course: mistake.courseName)
            if mistakeByKey[key] == nil { mistakeByKey[key] = mistake }
        }
        let existingCourses = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        var courseByName: [String: Course] = [:]
        for course in existingCourses {
            courseByName[course.name.lowercased()] = course
        }
        var addedQuestions = 0
        var addedMistakes = 0
        var changed = false

        for draft in drafts where selected.contains(draft.id) {
            let courseName = draft.question.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !courseName.isEmpty, courseByName[courseName.lowercased()] == nil {
                let course = Course(name: courseName)
                context.insert(course)
                courseByName[courseName.lowercased()] = course
                changed = true
            }
            let key = questionKey(stem: draft.question.stem, course: draft.question.courseName)
            let questionToUse: StudyQuestion
            if let existing = questionByKey[key] {
                questionToUse = existing
            } else {
                context.insert(draft.question)
                questionByKey[key] = draft.question
                addedQuestions += 1
                changed = true
                questionToUse = draft.question
            }

            guard target == .mistakes else { continue }
            if mistakeByKey[key] == nil {
                let linkedCourse = courseByName[courseName.lowercased()]
                let mistake = Mistake(
                    courseName: questionToUse.courseName,
                    questionType: mistakeQuestionType(for: questionToUse.type),
                    stem: questionToUse.stem,
                    options: questionToUse.options,
                    answer: questionToUse.correctAnswerText,
                    blankGroups: questionToUse.type == .blank ? questionToUse.effectiveBlankGroups : [],
                    explanation: questionToUse.analysis,
                    imageFileNames: questionToUse.imageFileNames,
                    createdAt: draft.mistake?.wrongAt ?? .now,
                    questionID: questionToUse.id,
                    wrongCount: 1,
                    userAnswer: draft.mistake?.userAnswer ?? "",
                    errorTags: draft.mistake?.errorTags ?? [],
                    errorAnalysis: draft.mistake?.errorAnalysis ?? "",
                    addedByRaw: "ai-import",
                    course: linkedCourse
                )
                context.insert(mistake)
                mistakeByKey[key] = mistake
                addedMistakes += 1
                changed = true
            } else if let mistake = mistakeByKey[key] {
                if let meta = draft.mistake {
                    if !meta.userAnswer.isEmpty { mistake.userAnswer = meta.userAnswer }
                    if !meta.errorTags.isEmpty { mistake.errorTags = meta.errorTags }
                    if !meta.errorAnalysis.isEmpty { mistake.errorAnalysis = meta.errorAnalysis }
                    mistake.addedByRaw = "ai-import"
                    if mistake.questionID == nil { mistake.questionID = questionToUse.id }
                    if questionToUse.type == .blank, mistake.blankGroups.isEmpty {
                        mistake.blankGroups = questionToUse.effectiveBlankGroups
                    }
                    if mistake.imageFileNames.isEmpty, !questionToUse.imageFileNames.isEmpty {
                        mistake.imageFileNames = questionToUse.imageFileNames
                    }
                    changed = true
                }
            }
        }
        if changed { try? context.save() }
        return (addedQuestions, addedMistakes)
    }

    // MARK: Helpers

    private static func loadPayload(data: Data) throws -> Payload {
        if data.prefix(2) == Data([0x50, 0x4B]) {
            let archive = try StudyBuddyZipArchive(data: data)
            let candidates = archive.entries.keys
                .filter { $0 == "manifest.json" || $0.hasSuffix("/manifest.json") }
                .sorted { $0.count < $1.count }
            guard let manifestName = candidates.first, let manifestData = archive.entries[manifestName] else {
                throw StudyBuddyArchiveError.message("压缩包根部缺少 manifest.json")
            }
            let base = manifestName == "manifest.json"
                ? ""
                : String(manifestName.dropLast("manifest.json".count))
            var files: [String: Data] = [:]
            for (name, value) in archive.entries where name != manifestName {
                if base.isEmpty {
                    files[name] = value
                } else if name.hasPrefix(base) {
                    files[String(name.dropFirst(base.count))] = value
                }
            }
            guard let manifest = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any] else {
                throw StudyBuddyArchiveError.message("manifest.json 必须是 JSON 对象")
            }
            return Payload(manifest: manifest, files: files)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let manifest = object as? [String: Any] else {
            throw StudyBuddyArchiveError.message("文件不是有效的 ZIP 或 JSON 格式")
        }
        return Payload(manifest: manifest, files: [:])
    }

    private static func normalizedAssetPath(_ value: String) -> String? {
        var path = value
        if let decoded = value.removingPercentEncoding { path = decoded }
        path = path.replacingOccurrences(of: "\\", with: "/")
        guard path.hasPrefix("assets/"), !path.contains("..") else { return nil }
        return path
    }

    private static func legacyQuestions(from value: Any?) -> [MagicQuizQuestion] {
        guard let items = value as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            let prompt = string(item["prompt"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !prompt.isEmpty else { return nil }
            return MagicQuizQuestion(
                kind: string(item["kind"]).nilIfEmpty ?? "boolean",
                prompt: prompt,
                options: stringArray(item["options"]),
                answer: string(item["answer"]),
                answers: stringArray(item["answers"]),
                explanation: string(item["explanation"])
            )
        }
    }

    private static func encodeQuestions(_ questions: [MagicQuizQuestion]) -> String {
        guard !questions.isEmpty, let data = try? JSONEncoder().encode(questions),
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    private static func parseBlankGroups(_ value: Any?) -> [[String]] {
        guard let items = value as? [Any] else { return [] }
        var groups: [[String]] = []
        var loose: [String] = []
        for item in items {
            if let text = item as? String, !text.isEmpty {
                loose.append(text)
            } else if let dict = item as? [String: Any], let values = dict["accepted"] as? [String] {
                let accepted = values.filter { !$0.isEmpty }
                if !accepted.isEmpty { groups.append(accepted) }
            }
        }
        if !loose.isEmpty {
            if groups.isEmpty {
                groups = [loose]
            } else {
                groups.append(loose)
            }
        }
        return groups
    }

    private static let markdownImageRegex = try? NSRegularExpression(
        pattern: #"!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)"#
    )

    private static func importImages(
        in text: String,
        payloadFiles: [String: Data],
        label: String,
        imageFileNames: inout [String],
        warnings: inout [String]
    ) -> String {
        guard let regex = markdownImageRegex, !text.isEmpty else { return text }
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, range: range)
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for match in matches {
            guard match.numberOfRanges > 2 else { continue }
            let rawPath = nsText.substring(with: match.range(at: 2))
            let path = rawPath.removingPercentEncoding ?? rawPath
            if let data = payloadFiles[path] ?? payloadFiles[rawPath] {
                if let saved = LumenFiles.saveMagicFile(data: data, preferredName: path) {
                    if !imageFileNames.contains(saved) { imageFileNames.append(saved) }
                } else {
                    warnings.append("\(label)的图片保存失败：\(path)")
                }
            } else {
                warnings.append("\(label)的图片资源不存在：\(path)")
            }
        }
        for match in matches.reversed() {
            let alt = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            mutable.replaceCharacters(in: match.range, with: alt.isEmpty ? "图片" : alt)
        }
        return mutable as String
    }

    private static func importAttachments(
        from value: Any?,
        payloadFiles: [String: Data],
        label: String,
        attachmentNames: inout [String],
        warnings: inout [String]
    ) {
        guard let items = value as? [Any] else { return }
        for item in items {
            guard attachmentNames.count < 40 else { break }
            var path = ""
            var displayName = ""
            if let dict = item as? [String: Any] {
                path = string(dict["path"])
                displayName = string(dict["name"])
            } else if let text = item as? String {
                path = text
            }
            guard !path.isEmpty else { continue }
            let decodedPath = path.removingPercentEncoding ?? path
            guard let data = payloadFiles[path] ?? payloadFiles[decodedPath] else {
                warnings.append("\(label)的附件不存在：\(path)")
                continue
            }
            let preferredName = displayName.isEmpty
                ? (decodedPath as NSString).lastPathComponent
                : displayName
            if let saved = LumenFiles.saveMagicFile(data: data, preferredName: preferredName) {
                if !attachmentNames.contains(saved) { attachmentNames.append(saved) }
            } else {
                warnings.append("\(label)的附件保存失败：\(preferredName)")
            }
        }
    }

    private static func importRawImageList(
        _ value: Any?,
        payloadFiles: [String: Data],
        label: String,
        imageFileNames: inout [String],
        warnings: inout [String]
    ) {
        guard let items = value as? [Any] else { return }
        for item in items {
            guard imageFileNames.count < 40 else { break }
            let path: String
            if let text = item as? String {
                path = text
            } else if let dict = item as? [String: Any] {
                path = string(dict["path"])
            } else {
                path = ""
            }
            guard !path.isEmpty else { continue }
            let decodedPath = path.removingPercentEncoding ?? path
            guard let data = payloadFiles[path] ?? payloadFiles[decodedPath] else {
                warnings.append("\(label)的图片资源不存在：\(path)")
                continue
            }
            if let saved = LumenFiles.saveMagicFile(data: data, preferredName: decodedPath) {
                if !imageFileNames.contains(saved) { imageFileNames.append(saved) }
            } else {
                warnings.append("\(label)的图片保存失败：\(decodedPath)")
            }
        }
    }

    private static func parseFlashcardRefs(_ value: Any?) -> [String] {
        guard let items = value as? [Any] else { return [] }
        var refs: [String] = []
        for item in items {
            if let text = item as? String, !text.isEmpty {
                refs.append(text)
            } else if let dict = item as? [String: Any] {
                let id = string(dict["id"])
                let title = string(dict["title"])
                if !id.isEmpty { refs.append(id) } else if !title.isEmpty { refs.append(title) }
            }
            if refs.count >= 10 { break }
        }
        return refs
    }

    private static func parseMistake(_ value: Any?) -> StudyMistakeDraft? {
        guard let dict = value as? [String: Any] else { return nil }
        var draft = StudyMistakeDraft()
        draft.userAnswer = string(dict["wrongAnswer"])
        draft.errorTags = stringArray(dict["errorTags"]).filter { !$0.isEmpty }
        draft.errorAnalysis = string(dict["errorAnalysis"])
        if let rawDate = string(dict["wrongAt"]).nilIfEmpty {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            draft.wrongAt = formatter.date(from: rawDate)
                ?? ISO8601DateFormatter().date(from: rawDate)
                ?? dateOnly(rawDate)
        }
        return draft
    }

    private static func dateOnly(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    private static func mistakeQuestionType(for type: StudyQuestionType) -> MistakeQuestionType {
        switch type {
        case .single, .multiple: return .choice
        case .blank: return .fill
        case .judge: return .judge
        default: return .other
        }
    }

    private static func questionKey(stem: String, course: String) -> String {
        let normalizedStem = stem
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .lowercased()
        let normalizedCourse = course.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(normalizedStem)|\(normalizedCourse)"
    }

    private static func optionLetter(_ index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        guard index >= 0, index < letters.count else { return "?" }
        return String(letters[index])
    }

    private static func string(_ value: Any?) -> String {
        switch value {
        case let value as String: return value
        case let value as NSNumber: return value.stringValue
        default: return ""
        }
    }

    private static func stringArray(_ value: Any?) -> [String] {
        if let list = value as? [String] { return list }
        if let list = value as? [Any] { return list.map { string($0) }.filter { !$0.isEmpty } }
        return []
    }

    private static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value) }
        return nil
    }

    private static func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String { return Double(value) }
        return nil
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        if let value = value as? String {
            switch value.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        }
        return nil
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
