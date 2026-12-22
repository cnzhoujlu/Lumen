import Foundation

enum StudyAIPromptBuilder {
    private static let granularityDescriptions: [Int: String] = [
        1: "只保留最核心的定义、公式、定理与结论；不写推导、例题和边缘情况。",
        2: "核心定义/结论 + 关键适用条件；可保留至多一个极短例证；省略次要细节。",
        3: "定义、条件、结论、方法步骤、关键例子/反例；跳过背景故事和重复内容。",
        4: "在标准基础上补充推导思路、易错点、对比辨析和更多边界条件。",
        5: "尽量覆盖资料中可考的细节、例外、变式与高频陷阱；仍要合并重复并保持精炼。",
    ]

    static func prompt(
        for target: StudyAITarget,
        cardSettings: StudyFlashcardPromptSettings,
        quizSettings: StudyQuizPromptSettings,
        courses: [String]
    ) -> String {
        switch target {
        case .flashcards:
            return flashcardPrompt(settings: cardSettings, courses: courses)
        case .questions:
            return quizPrompt(settings: quizSettings, courses: courses, mistakes: false)
        case .mistakes:
            return quizPrompt(settings: quizSettings, courses: courses, mistakes: true)
        }
    }

    // MARK: Flashcards

    private static func flashcardPrompt(settings: StudyFlashcardPromptSettings, courses: [String]) -> String {
        let coursesText = courses.isEmpty
            ? "（当前手机课程库为空；如能判断，请给出简洁的新课程名）"
            : courses.map { "- \($0)" }.joined(separator: "\n")
        let language = StudyAIOptions.label(StudyAIOptions.language, settings.language)
        let imagePolicy = StudyAIOptions.label(StudyAIOptions.flashcardImagePolicy, settings.imagePolicy)
        let cover = coverInstruction(for: settings.coverMode)
        let granularity = min(max(settings.granularity, 1), 5)
        let focus = settings.focus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "无侧重（按资料整体覆盖）" : settings.focus
        let exclude = settings.exclude.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "无" : settings.exclude
        let extra = settings.extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "无" : settings.extra
        let course = settings.defaultCourse.isEmpty
            ? "由 AI 根据资料判断（优先匹配课程库）" : settings.defaultCourse
        let maxCards = settings.clampedMaxCards.isEmpty ? "不设上限（按资料覆盖范围提取）" : "\(settings.clampedMaxCards) 张"
        let importancePolicy = settings.defineImportance
            ? "本次开启「AI 定义重要程度」：每张卡额外输出整数 importance（1–10）。1–2 为边缘补充，3–4 为次要，5 为一般，6–7 为重要，8–9 为核心，10 为必须掌握。请按实际重要性区分，不要每张都给同一分值。"
            : "本次未开启「AI 定义重要程度」：不要输出 importance，应用会使用默认值 5。"
        let reviewPolicy = settings.defineReviewIndex
            ? "本次开启「AI 定义回顾指数」：每张卡额外输出整数 reviewIndex（1–20）。1–5 为陌生/高频回顾，6–10 为基础，11–15 为熟练，16–20 为高度熟悉。请合理区分，不要每张都给同一值。"
            : "本次未开启「AI 定义回顾指数」：不要输出 reviewIndex，应用会使用默认值 5。"

        return """
        你是一名严谨的课程知识点整理助手。请使用已加载的 Skill「Lumen Studybuddy 闪卡提取」（id: lumen-flashcard-extractor）完成本次任务；开始前先完整阅读该 Skill。
        如果你没有加载这个 Skill，请先停下来，让用户提供或安装 Skill，不要自行猜测 .studybuddyf 的格式。

        我会上传一组课程资料（PPT/PPTX、PDF、DOC/DOCX、Markdown、TXT、图片等）。请读取全部资料，按下面的设置提取闪卡，并生成一个 .studybuddyf 文件。

        ## 本次提取设置
        - 重点提取：\(focus)
        - 减少或不提取：\(exclude)
        - 提取精细度：\(granularity)/5
          \(granularityDescriptions[granularity] ?? "")
        - 输出语言：\(language)
        - 图片策略：\(imagePolicy)
        - 闪卡封面：\(StudyAIOptions.label(StudyAIOptions.coverMode, settings.coverMode))
        - AI 定义重要程度：\(settings.defineImportance ? "开启（1–10 整数）" : "关闭（不输出，使用默认 5）")
        - AI 定义回顾指数：\(settings.defineReviewIndex ? "开启（1–20 整数）" : "关闭（不输出，使用默认 5）")
        - 最多生成卡片数：\(maxCards)
        - 默认关联课程：\(course)
        - 可用课程库：
        \(coursesText)
        - 补充要求：\(extra)

        ## 封面设置
        \(cover)
        图片策略只约束正文中的内容图片；闪卡封面按本次「闪卡封面」模式独立执行。封面图同样必须放在 assets/ 中，封面字段不能使用远程图片 URL。

        ## AI 定义字段
        \(importancePolicy)
        \(reviewPolicy)

        ## 必须遵守
        1. 不重不落：遍历全部文件、页/幻灯片和章节；同一个知识点只生成一张卡；按提取精细度与上述排除项筛选后，覆盖所有应保留的知识点。数量上限以本次设置为准；未填写上限时按资料覆盖范围完整提取，不要自行设定数量上限，也不要为了凑数拆分或保留重复卡。
        2. 精准：每个定义、公式、条件、单位、结论都必须以资料为依据，不得编造。完成第一版后，必须按 Skill 执行“源材料→卡片”和“卡片→源材料”的二次双向核对。
        3. 精炼但不繁杂：每张卡只表达一个独立知识点；优先保留核心定义、条件、公式、方法和易错点。
        4. 关联课程：默认把本次提取的闪卡关联到默认关联课程；只有确认某部分资料属于其他课程时，才在对应卡片中用 course 覆盖。优先使用可用课程库中的课程名。
        5. 图片：遵守上述图片策略。需要图片时存入 .studybuddyf 的 assets/ 目录，并用 ![...](assets/...) 相对路径引用；不要使用远程图片 URL。
        6. 卡片正文使用 Skill 支持的 Markdown 子集；不要使用原始 HTML、Markdown 表格或 LaTeX 数学渲染。复杂公式、几何图或图表可截图作为图片。
        7. 字段边界：常规字段只输出 title、summary、content、course、attachments；按本次封面设置只允许输出 coverPreset（学科）或 coverImage（AI 绘图 / AI 搜索）之一；按开关分别允许输出 importance 和 reviewIndex。不要输出 favorite、pinned、reminder、color、viewCount、lastReviewedAt。
        8. 输出一个 ZIP 格式的 .studybuddyf 文件，文件名为“主题-flashcards.studybuddyf”。ZIP 根部必须有 manifest.json（format: "studybuddyf", formatVersion: 1），图片和附件放在 assets/ 下；按 Skill 的格式和大小限制打包。不要只返回零散 Markdown 或 JSON。
        9. 完成后给出简短中文说明（卡片数、覆盖的文件、关联课程、图片/附件、封面模式及 AI 搜索回退情况、是否输出 AI 定义的重要性/回顾指数、省略或存疑的内容），并提供可下载的 .studybuddyf 文件。
        """
    }

    private static func coverInstruction(for mode: String) -> String {
        switch mode {
        case "subject":
            return "本次封面模式为「学科」：每张卡输出 coverPreset，取值只能是 math（数学）、science（理科）、humanities（文科）、language（语言）、cs（计算机）、biology（生物）之一。不要输出 coverImage。若确实无法判断，省略 coverPreset，由应用回退默认封面。"
        case "ai-draw":
            return "本次封面模式为「AI 绘图」：为每张卡生成一张符合该卡知识点的 SVG 背景图，存入 assets/ 并在该卡写 coverImage（例如 \"assets/cover-01.svg\"）。SVG 只做背景，不要把标题或大段文字画进去，标题文字由应用叠加；画面应简洁、与内容相关，并在标题区域保持足够对比度。SVG 必须自包含（带 xmlns 与 viewBox），不得引用外部资源或脚本。不要输出 coverPreset，不得使用外部图片 URL。"
        case "ai-search":
            return "本次封面模式为「AI 搜索」：优先联网搜索与卡片内容直接相关且适合作为背景的图片；成功后保存到 assets/（例如 \"assets/cover-01.jpg\"）并在该卡写 coverImage。不要输出 coverPreset，不得只写外部图片 URL。若搜索不到合适图片，则按「AI 绘图」规则生成 SVG 并写 coverImage；若仍不能生成，则省略 coverImage 和 coverPreset，由应用回退默认封面。"
        default:
            return "本次封面模式为「默认」：不要输出 coverPreset 或 coverImage。应用会为本次这一整批卡片统一使用一个随机渐变色 + 标题文字。"
        }
    }

    // MARK: Questions / mistakes

    private static func quizPrompt(
        settings: StudyQuizPromptSettings,
        courses: [String],
        mistakes: Bool
    ) -> String {
        let courseLines = courses.isEmpty
            ? "（当前手机课程库为空；如能判断，请给出简洁的新课程名）"
            : courses.map { "- \($0)" }.joined(separator: "\n")
        let language = StudyAIOptions.label(StudyAIOptions.language, settings.language)
        let imagePolicy = StudyAIOptions.label(StudyAIOptions.quizImagePolicy, settings.imagePolicy)
        let depthText: String
        switch settings.answerDepth {
        case "low": depthText = "Low：独立作答并做基础自检（单位、符号、选项对应）；不主动检索。"
        case "max": depthText = "Max：多方法、多来源交叉验证；优先查权威教材、官方答案与可靠题库，并逐项验算。"
        default: depthText = "High：二次验证（换方法、重新推导、代回验算、边界检查）；有检索能力时核对关键结论。"
        }
        let focus = settings.focus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "无额外侧重（按资料整体覆盖）" : settings.focus
        let exclude = settings.exclude.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "无" : settings.exclude
        let extra = settings.extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "无" : settings.extra
        let course = settings.defaultCourse.isEmpty
            ? "由 AI 根据资料判断（优先匹配课程库）" : settings.defaultCourse
        let maxQuestions = settings.clampedMaxQuestions.isEmpty
            ? "不设上限（按资料覆盖范围提取）" : "\(settings.clampedMaxQuestions) 题"
        let selectedTypes = settings.types.compactMap { raw in
            StudyQuestionType(rawValue: raw)?.label
        }
        let typeRule: String
        switch settings.typeFilterMode {
        case "include":
            typeRule = selectedTypes.isEmpty ? "只提取指定题型（尚未勾选具体题型，按全部处理）" : "只提取以下题型：\(selectedTypes.joined(separator: "、"))"
        case "exclude":
            typeRule = selectedTypes.isEmpty ? "不排除任何题型" : "排除以下题型：\(selectedTypes.joined(separator: "、"))"
        default:
            typeRule = "全部题型"
        }
        let dedupe = StudyAIOptions.label(StudyAIOptions.dedupe, settings.dedupe)
        let solveMissing = StudyAIOptions.label(StudyAIOptions.solveMissing, settings.solveMissing)
        let sourceFallback = StudyAIOptions.label(StudyAIOptions.sourceFallback, settings.sourceFallback)
        let sourceOverride = settings.sourceOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        let scoreMissing = StudyAIOptions.label(StudyAIOptions.scoreMissing, settings.scoreMissing)
        let date = dateStrings()
        let matchSection = settings.matchFlashcards
            ? "\n## 闪卡匹配\n我会（在上传资料之外）提供由 Lumen Studybuddy 导出的 `lumen-flashcards-ref.json` 闪卡参考文件。请只引用其中真实存在的闪卡 id / 标题，选择与本题知识考点直接相关的闪卡，每题最多 3 张；没有把握就留空，不要编造 id。若我没有提供闪卡参考文件，请向我索要或留空匹配结果。"
            : ""

        if mistakes {
            let mistakeRule = StudyAIOptions.label(StudyAIOptions.mistakeRule, settings.mistakeRule)
            let analysis = StudyAIOptions.label(StudyAIOptions.errorAnalysis, settings.errorAnalysis)
            let recordWrong = settings.recordWrongAnswer
                ? "记录；写入每道题的 mistake.wrongAnswer"
                : "不记录；不要输出 mistake.wrongAnswer"
            return """
            你是一名严谨的批改资料 → 错题提取助手。请使用已加载的 Skill「Lumen Studybuddy 错题提取」（id: lumen-mistake-extractor）完成本次任务；开始前先完整阅读该 Skill。
            如果你没有加载这个 Skill，请先停下来，让用户提供或安装 Skill，不要自行猜测 .studybuddyq 的格式。

            我会上传一组批改过的试卷、作业或错题截图（图片、PDF、PPT/PPTX、DOC/DOCX、Markdown、TXT 等）。请读取全部资料，按下面的设置只提取错题，并生成一个用于错题导入的 .studybuddyq 文件。
            客户端会把本文件中的每道题先写入共享题库，再在错题本建立/更新错题档案；不要把这些错题做成独立于题库的第二套题目。

            ## 本次提取设置
            - 重点提取的知识点 / 章节：\(focus)
            - 减少或不提取的内容：\(exclude)
            - 题型筛选：\(typeRule)
            - 错题判定：\(mistakeRule)
            - 记录我的错答：\(recordWrong)
            - 错因分析：\(analysis)
            - 答案自查深度：\(settings.answerDepth.uppercased()) —— \(depthText)
            - 输出语言：\(language)
            - 图片策略：\(imagePolicy)
            - 默认关联课程：\(course)
            - 可用课程库：
            \(courseLines)
            - 最多提取题数：\(maxQuestions)
            - 去重强度：\(dedupe)
            - 资料中没有答案时：\(solveMissing)
            - 关联闪卡：\(settings.matchFlashcards ? "匹配已有闪卡（见下方闪卡参考文件说明）" : "不进行闪卡匹配，留空即可")
            - 来源缺失时：\(sourceFallback)
            - 本轮强制来源：\(sourceOverride.isEmpty ? "未强制；由 AI 根据资料判断" : "「\(sourceOverride)」；本批所有题目的 source 必须使用该值")
            - 分值缺失时：\(scoreMissing)
            - 补充要求：\(extra)
            - 当前提取日期：\(date.0)

            ## 必须遵守
            1. 只提取错题。批改资料中明确做对的题不得收录；只有用户在设置中明确允许时，才可收录空题、未作答、写“不会”或不确定的题。若本批资料没有符合条件的错题，不要生成空包，直接向我说明。
            2. 错题必须同时是可进入共享题库的完整题目。每道题都要有完整的题干、题型、答案/解析、课程和元数据；客户端会先写入题库，再建立错题档案。不得输出“只有错题信息、没有完整题目”的条目。
            3. 用户错答与标准答案严格分离。批改资料中的红叉、批注、计算过程、用户作答不能当作标准答案；选择题不得因为用户选了某个错误选项就改变正确选项。
            4. 准确识别题型：单选、多选、填空、判断、证明、解答、作图、其他。选择题用 options[].correct 表示答案，判断题用 answerBoolean，填空题提供 answer 与 blanks（可接受答案，支持多个空、每空多个答案）。
            5. 答案优先级：资料中明确的标准答案/解析优先匹配原答案（answerSource: original）；没有时由 AI 自行解答（ai-solved）；使用搜索核对时标 searched；不确定的在 reviewNote 标出并降低 answerConfidence。
            6. 拍照/截图必须做 OCR 复核，重点核对上下标、分式、根号、正负号、不等号、单位、选项编号与否定词。检查批改痕迹是否被误当成题干。
            7. 难度（1–5 整数）与经典度（must/classic/normal/innovative/rare）由你综合题目来源、步骤、概念深度、出现频率、教材强调程度判断；不要只凭学生做错就判难。
            8. 来源：优先从文件标题、文件名、试卷标题、页眉页脚识别；不能编造。若本轮设置了强制来源，所有题目的 source 必须逐字使用该值；未强制时不得按文件、图片、截图、页码、题号、小节或题型拆分来源，也不得在来源末尾追加括号说明。
            9. 自动识别课程：优先使用可用课程库中的名称；明确属于其他课程时在题目级 course 覆盖。
            10. 去重：同批资料内部去重，并与此前明确提供的题库/错题参考去重；保留原答案/解析更可靠、图片更完整、来源更明确的一条。
            11. 标签：提取章节、知识点、方法名等；标题简短；hint 只在明显且不泄题时填写。
            12. 数量上限遵循上面的「最多提取题数」设置，未填写时不设上限、按资料覆盖范围完整提取。每题最多 100 个选项；manifest.json ≤16 MB；单个素材 ≤25 MB；素材总量 ≤200 MB；图片只能放在 ZIP 的 assets/ 中并用 ![说明](assets/...) 引用。
            13. 错题字段遵守下面的约定；不要在题目字段里重复写入错题元数据，也不要把错题只放在 mistake 对象里。
            14. 整套题答案匹配：资料中若含独立答案页、答案表或答案索引，先识别它对应的整套题（标题/来源/题号/题干/选项/题量/题型/日期），按整套做整体匹配；证据不足时不得硬套，必须逐题核对并在 reviewNote 记录疑点。

            ## 错题输出约定
            - `.studybuddyq` 根级 manifest 中设置 "forMistakes": true。
            - 每道题在标准题目字段之外输出一个 `mistake` 对象：
              - wrongAnswer：用户最终写下的错误答案（选择题写字母和/或选项内容；未作答或“不会”按实际记录）；若设置关闭记录错答，则省略。
              - errorTags：错因标签数组，例如 ["概念不清", "方法不会"]；若错因分析关闭，则省略。
              - errorAnalysis：基于证据的错因分析；若错因分析关闭，则省略。
              - wrongAt：能从资料判断错题日期时写 ISO 日期或日期字符串；无法判断时省略，不要编造。
            - 所有收录的题都会被客户端写入共享题库并加入错题本；题目字段必须完整，否则整份导入会被拒绝。
            - 错答和错因只放在 mistake 对象中；标准答案、解析和选项正误仍按题库格式输出。

            ## 输出
            生成一个真实的 ZIP 压缩包，扩展名为 `.studybuddyq`；根部必须包含 `manifest.json`（format: "studybuddyq", formatVersion: 1, forMistakes: true）和可选的 `assets/`。不要只返回散装 JSON 或 Markdown。
            完成后用简短中文汇报：文件名、错题数量、读取的文件、未能确认/跳过的题、记录了多少条我的错答、错因分析是否开启、原答案/AI 解答/检索核对数量、去重数量、关联闪卡数量，以及哪些题无法读取或存疑。
            \(matchSection)
            """
        }

        return """
        你是一名严谨的课程资料 → 自测题目提取助手。请使用已加载的 Skill「Lumen Studybuddy 题目提取」（id: lumen-question-extractor）完成本次任务；开始前先完整阅读该 Skill。
        如果你没有加载这个 Skill，请先停下来，让用户提供或安装 Skill，不要自行猜测 .studybuddyq 的格式。

        我会上传一组题目资料（截图、照片、PDF、PPT/PPTX、DOC/DOCX、Markdown、TXT 等）。请读取全部资料，按下面的设置提取题目，并生成一个 .studybuddyq 文件。

        ## 本次提取设置
        - 重点提取的知识点 / 章节：\(focus)
        - 减少或不提取的内容：\(exclude)
        - 题型筛选：\(typeRule)
        - 答案自查深度：\(settings.answerDepth.uppercased()) —— \(depthText)
        - 输出语言：\(language)
        - 图片策略：\(imagePolicy)
        - 默认关联课程：\(course)
        - 可用课程库：
        \(courseLines)
        - 最多提取题数：\(maxQuestions)
        - 去重强度：\(dedupe)
        - 资料中没有答案时：\(solveMissing)
        - 关联闪卡：\(settings.matchFlashcards ? "匹配已有闪卡（见下方闪卡参考文件说明）" : "不进行闪卡匹配，留空即可")
        - 来源缺失时：\(sourceFallback)
        - 本轮强制来源：\(sourceOverride.isEmpty ? "未强制；由 AI 根据资料判断" : "「\(sourceOverride)」；本批所有题目的 source 必须使用该值")
        - 分值缺失时：\(scoreMissing)
        - 补充要求：\(extra)
        - 当前提取日期：\(date.0)

        ## 必须遵守
        1. 只提取题目本身。图片中有用户手写的答案、勾画、批改痕迹时，一律忽略，不得当作标准答案；同时检查笔迹是否改动题干/选项，有则在 reviewNote 说明，并以原始印刷/电子题为准。
        2. 准确识别题型：单选、多选、填空、判断、证明、解答、作图、其他。选择题用 options[].correct 表示答案，判断题用 answerBoolean，填空题提供 answer 与 blanks（可接受答案，支持多个空、每空多个答案）。
        3. 答案优先级：资料中明确的标准答案/解析优先匹配原答案（answerSource: original）；没有时由 AI 自行解答（ai-solved）；使用搜索核对时标 searched；不确定的在 reviewNote 标出并降低 answerConfidence。
        4. 拍照/截图必须做 OCR 复核，重点核对上下标、分式、根号、正负号、不等号、单位、选项编号与否定词。识别不确定的写入 reviewNote，必要时从原图裁剪清晰图片嵌入题目/选项/答案/解析。
        5. 难度（1–5 整数）与经典度（must/classic/normal/innovative/rare）由你综合题目来源、步骤、概念深度、出现频率、教材强调程度判断；不要只凭题目长度或用户是否做错来判断。
        6. 来源：优先从文件标题、文件名、试卷标题、页眉页脚识别；不能编造。若本轮设置了强制来源，所有题目的 source 必须逐字使用该值；未强制时不得按文件、图片、截图、页码、题号、小节或题型拆分来源，也不得在来源末尾追加括号说明。
        7. 自动识别课程：优先使用可用课程库中的名称；明确属于其他课程时在题目级 course 覆盖。
        8. 去重：同批资料内部以及（若提供了当前题库参考文件）与现有题库去重；保留有原答案/原解析、图片完整、来源明确的一条；不要误删真正的变式题。
        9. 标签：提取章节、知识点、方法名等；标题简短；hint 只在明显且不泄题时填写。
        10. 数量上限遵循上面的「最多提取题数」设置，未填写时不设上限、按资料覆盖范围完整提取。每题最多 100 个选项；manifest.json ≤16 MB；单个素材 ≤25 MB；素材总量 ≤200 MB；图片只能放在 ZIP 的 assets/ 中并用 ![说明](assets/...) 引用，不允许远程图片 URL。
        11. 整套题答案匹配：资料中若含独立答案页、答案表或答案索引，先识别它对应的整套题（标题/来源/题号/题干/选项/题量/题型/日期），按整套做整体匹配；证据不足时不得硬套，必须逐题核对并在 reviewNote 记录依据与疑点。

        ## 输出
        生成一个真实的 ZIP 压缩包，扩展名为 `.studybuddyq`；根部必须包含 `manifest.json`（format: "studybuddyq", formatVersion: 1）和可选的 `assets/`。不要只返回散装 JSON 或 Markdown。
        完成后用简短中文汇报：文件名、题目数量与题型统计、读取的文件、新建/匹配的课程、OCR/笔迹疑点、原答案/AI 解答/检索核对数量、去重数量、关联闪卡数量、跳过或无法读取的内容。
        \(matchSection)
        """
    }

    private static func dateStrings() -> (String, String) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let dashed = formatter.string(from: Date())
        formatter.dateFormat = "yyyyMMdd"
        return (dashed, formatter.string(from: Date()))
    }
}
