import Foundation
import SwiftData

enum VocabDeckKind: String, Codable, CaseIterable {
    case wordbook
    case exam
    case scenario
    case custom
}

@Model
final class VocabDeck {
    @Attribute(.unique) var id: String
    var name: String
    var summary: String
    var difficulty: String
    var author: String
    var kindRaw: String
    var isBuiltIn: Bool
    /// SF Symbol name for a bundled deck, or an HTTPS URL for a deck fetched
    /// from the question-bank catalog. Empty means "derive from kind".
    var cover: String?
    var browseCount: Int = 0
    var studyRounds: Int = 0
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \VocabWord.deck)
    var words: [VocabWord] = []

    init(
        id: String = UUID().uuidString,
        name: String,
        summary: String = "",
        difficulty: String = "入门",
        author: String = "Lumen",
        kind: VocabDeckKind = .custom,
        isBuiltIn: Bool = false,
        cover: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.difficulty = difficulty
        self.author = author
        self.kindRaw = kind.rawValue
        self.isBuiltIn = isBuiltIn
        self.cover = cover
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var kind: VocabDeckKind {
        get { VocabDeckKind(rawValue: kindRaw) ?? .custom }
        set { kindRaw = newValue.rawValue }
    }

    var sortedWords: [VocabWord] {
        words.sorted { $0.term.localizedCaseInsensitiveCompare($1.term) == .orderedAscending }
    }

    var averageAccuracy: Double {
        let seen = words.reduce(0) { $0 + $1.seenCount }
        let correct = words.reduce(0) { $0 + $1.correctCount }
        return seen > 0 ? Double(correct) / Double(seen) : 0
    }
}

@Model
final class VocabWord {
    @Attribute(.unique) var id: String
    var term: String
    var meaning: String
    var phonetic: String
    var partOfSpeech: String
    var tags: [String]
    var example: String
    var exampleTranslation: String
    var seenCount: Int = 0
    var correctCount: Int = 0
    var wrongCount: Int = 0
    var forgotCount: Int = 0
    var unmasteredCount: Int = 0
    var createdAt: Date
    var updatedAt: Date

    var deck: VocabDeck?

    init(
        id: String = UUID().uuidString,
        term: String,
        meaning: String,
        phonetic: String = "",
        partOfSpeech: String = "",
        tags: [String] = [],
        example: String = "",
        exampleTranslation: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.term = term
        self.meaning = meaning
        self.phonetic = phonetic
        self.partOfSpeech = partOfSpeech
        self.tags = tags
        self.example = example
        self.exampleTranslation = exampleTranslation
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var accuracy: Double {
        seenCount > 0 ? Double(correctCount) / Double(seenCount) : 0
    }

    var wrongRate: Double {
        seenCount > 0 ? Double(wrongCount) / Double(seenCount) : 0
    }
}

@Model
final class VocabSessionRecord {
    var id: String = UUID().uuidString
    var deckID: String
    var deckName: String
    var startedAt: Date
    var endedAt: Date
    var total: Int
    var correct: Int
    var wrong: Int
    var forgot: Int
    var unmastered: Int
    var skipped: Int
    var duration: Double

    init(deckID: String, deckName: String, startedAt: Date, endedAt: Date, total: Int, correct: Int, wrong: Int, forgot: Int, unmastered: Int, skipped: Int, duration: Double) {
        self.deckID = deckID
        self.deckName = deckName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.total = total
        self.correct = correct
        self.wrong = wrong
        self.forgot = forgot
        self.unmastered = unmastered
        self.skipped = skipped
        self.duration = duration
    }
}

// MARK: - Built-in dictionaries

private struct VocabSeedFile: Decodable {
    let decks: [VocabSeedDeck]
}

private struct VocabSeedDeck: Decodable {
    let id: String
    let name: String
    let summary: String
    let difficulty: String
    let author: String
    let kind: String
    let cover: String?
    let words: [VocabSeedWord]
}

private struct VocabSeedWord: Decodable {
    let term: String
    let meaning: String
    let phonetic: String
    let partOfSpeech: String
    let example: String
    let exampleTranslation: String
    let tags: [String]
}

@MainActor
enum VocabSeeder {
    static func seedIfNeeded(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<VocabDeck>())) ?? []
        if existing.isEmpty {
            for deck in builtInDecks {
                let model = VocabDeck(
                    id: deck.id,
                    name: deck.name,
                    summary: deck.summary,
                    difficulty: deck.difficulty,
                    author: deck.author,
                    kind: VocabDeckKind(rawValue: deck.kind) ?? .exam,
                    isBuiltIn: true,
                    cover: deck.cover ?? ""
                )
                context.insert(model)
                for item in deck.words {
                    let word = VocabWord(
                        term: item.term,
                        meaning: item.meaning,
                        phonetic: item.phonetic,
                        partOfSpeech: item.partOfSpeech,
                        tags: item.tags,
                        example: item.example,
                        exampleTranslation: item.exampleTranslation
                    )
                    word.deck = model
                    context.insert(word)
                }
            }
        }
        ensureWordbook(context)
        try? context.save()
    }

    @discardableResult
    static func ensureWordbook(_ context: ModelContext) -> VocabDeck {
        let decks = (try? context.fetch(FetchDescriptor<VocabDeck>())) ?? []
        if let existing = decks.first(where: { $0.kind == .wordbook }) { return existing }
        let book = VocabDeck(
            id: "lumen.vocab.wordbook",
            name: "我的生词本",
            summary: "从单词卡片和背词过程中收集的生词。",
            difficulty: "个人",
            author: "我",
            kind: .wordbook,
            isBuiltIn: true
        )
        context.insert(book)
        return book
    }

    static func addToWordbook(_ word: VocabWord, context: ModelContext) {
        let book = ensureWordbook(context)
        let normalized = word.term.lowercased()
        guard !book.words.contains(where: { $0.term.lowercased() == normalized }) else { return }
        let copy = VocabWord(
            term: word.term,
            meaning: word.meaning,
            phonetic: word.phonetic,
            partOfSpeech: word.partOfSpeech,
            tags: word.tags + ["生词"],
            example: word.example,
            exampleTranslation: word.exampleTranslation
        )
        copy.deck = book
        context.insert(copy)
        try? context.save()
    }

    private static var builtInDecks: [VocabSeedDeck] {
        guard let data = seedJSON.data(using: .utf8),
              let file = try? JSONDecoder().decode(VocabSeedFile.self, from: data) else { return [] }
        return file.decks
    }

    private static let seedJSON = """
    {"decks":[
      {"id":"builtin.cet4","name":"CET-4 核心","summary":"大学英语四级高频基础词，适合每日热身。","difficulty":"入门","author":"Lumen","kind":"exam","words":[
        {"term":"abandon","meaning":"放弃；抛弃","phonetic":"/əˈbændən/","partOfSpeech":"v.","example":"Do not abandon your plan.","exampleTranslation":"不要放弃你的计划。","tags":["CET4","核心"]},
        {"term":"benefit","meaning":"好处；受益","phonetic":"/ˈbenɪfɪt/","partOfSpeech":"n./v.","example":"Reading benefits everyone.","exampleTranslation":"阅读让每个人受益。","tags":["CET4"]},
        {"term":"campus","meaning":"校园","phonetic":"/ˈkæmpəs/","partOfSpeech":"n.","example":"The campus is quiet at night.","exampleTranslation":"夜晚的校园很安静。","tags":["CET4"]},
        {"term":"decline","meaning":"下降；婉拒","phonetic":"/dɪˈklaɪn/","partOfSpeech":"v./n.","example":"Sales declined last month.","exampleTranslation":"上个月销量下降了。","tags":["CET4"]},
        {"term":"efficient","meaning":"高效的","phonetic":"/ɪˈfɪʃnt/","partOfSpeech":"adj.","example":"She is an efficient worker.","exampleTranslation":"她是一名高效的员工。","tags":["CET4"]},
        {"term":"frequent","meaning":"频繁的","phonetic":"/ˈfriːkwənt/","partOfSpeech":"adj.","example":"He makes frequent trips.","exampleTranslation":"他经常出差。","tags":["CET4"]},
        {"term":"generate","meaning":"产生；生成","phonetic":"/ˈdʒenəreɪt/","partOfSpeech":"v.","example":"The plan generated new ideas.","exampleTranslation":"这个计划带来了新想法。","tags":["CET4"]},
        {"term":"hesitate","meaning":"犹豫","phonetic":"/ˈhezɪteɪt/","partOfSpeech":"v.","example":"Do not hesitate to ask.","exampleTranslation":"不要犹豫，尽管问。","tags":["CET4"]},
        {"term":"impact","meaning":"影响；冲击","phonetic":"/ˈɪmpækt/","partOfSpeech":"n./v.","example":"The decision had a huge impact.","exampleTranslation":"这个决定产生了巨大影响。","tags":["CET4"]},
        {"term":"maintain","meaning":"维持；坚持","phonetic":"/meɪnˈteɪn/","partOfSpeech":"v.","example":"Maintain a healthy routine.","exampleTranslation":"保持健康的作息。","tags":["CET4"]}
      ]},
      {"id":"builtin.cet6","name":"CET-6 进阶","summary":"六级阅读与写作常见进阶词。","difficulty":"进阶","author":"Lumen","kind":"exam","words":[
        {"term":"ambiguous","meaning":"模棱两可的","phonetic":"/æmˈbɪɡjuəs/","partOfSpeech":"adj.","example":"His answer was ambiguous.","exampleTranslation":"他的回答模棱两可。","tags":["CET6"]},
        {"term":"coherent","meaning":"连贯的；一致的","phonetic":"/kəʊˈhɪərənt/","partOfSpeech":"adj.","example":"Write a coherent paragraph.","exampleTranslation":"写一个连贯的段落。","tags":["CET6"]},
        {"term":"deteriorate","meaning":"恶化","phonetic":"/dɪˈtɪəriəreɪt/","partOfSpeech":"v.","example":"The weather deteriorated quickly.","exampleTranslation":"天气迅速恶化。","tags":["CET6"]},
        {"term":"elaborate","meaning":"详尽的；详细说明","phonetic":"/ɪˈlæbərət/","partOfSpeech":"adj./v.","example":"Could you elaborate on that?","exampleTranslation":"你能详细说明一下吗？","tags":["CET6"]},
        {"term":"fluctuate","meaning":"波动","phonetic":"/ˈflʌktʃueɪt/","partOfSpeech":"v.","example":"Prices fluctuate every day.","exampleTranslation":"价格每天都在波动。","tags":["CET6"]},
        {"term":"intricate","meaning":"错综复杂的","phonetic":"/ˈɪntrɪkət/","partOfSpeech":"adj.","example":"The design is intricate.","exampleTranslation":"这个设计非常复杂。","tags":["CET6"]},
        {"term":"prevalent","meaning":"普遍的","phonetic":"/ˈprevələnt/","partOfSpeech":"adj.","example":"The habit is prevalent among students.","exampleTranslation":"这个习惯在学生中很普遍。","tags":["CET6"]},
        {"term":"scrutinize","meaning":"仔细检查","phonetic":"/ˈskruːtənaɪz/","partOfSpeech":"v.","example":"The report was scrutinized.","exampleTranslation":"这份报告被仔细审查。","tags":["CET6"]}
      ]},
      {"id":"builtin.travel","name":"机场与旅行","summary":"值机、登机、转机与入境的高频情景词。","difficulty":"实用","author":"Lumen","kind":"scenario","words":[
        {"term":"boarding pass","meaning":"登机牌","phonetic":"/ˈbɔːdɪŋ pɑːs/","partOfSpeech":"n.","example":"Please show your boarding pass.","exampleTranslation":"请出示您的登机牌。","tags":["旅行","机场"]},
        {"term":"departure","meaning":"出发；离港","phonetic":"/dɪˈpɑːtʃə/","partOfSpeech":"n.","example":"The departure gate is B12.","exampleTranslation":"登机口是 B12。","tags":["旅行","机场"]},
        {"term":"arrival","meaning":"到达；抵达","phonetic":"/əˈraɪvl/","partOfSpeech":"n.","example":"The arrival time is 8 p.m.","exampleTranslation":"到达时间是晚上八点。","tags":["旅行","机场"]},
        {"term":"customs","meaning":"海关","phonetic":"/ˈkʌstəmz/","partOfSpeech":"n.","example":"We went through customs quickly.","exampleTranslation":"我们很快通过了海关。","tags":["旅行","机场"]},
        {"term":"luggage","meaning":"行李","phonetic":"/ˈlʌɡɪdʒ/","partOfSpeech":"n.","example":"My luggage is missing.","exampleTranslation":"我的行李不见了。","tags":["旅行","机场"]},
        {"term":"delay","meaning":"延误；延迟","phonetic":"/dɪˈleɪ/","partOfSpeech":"n./v.","example":"The flight has a two-hour delay.","exampleTranslation":"航班延误了两个小时。","tags":["旅行","机场"]},
        {"term":"transfer","meaning":"转机；换乘","phonetic":"/ˈtrænsfɜː/","partOfSpeech":"n./v.","example":"I need to transfer in Tokyo.","exampleTranslation":"我需要在东京转机。","tags":["旅行","机场"]},
        {"term":"aisle seat","meaning":"靠过道座位","phonetic":"/aɪl siːt/","partOfSpeech":"n.","example":"I prefer an aisle seat.","exampleTranslation":"我更喜欢靠过道的座位。","tags":["旅行","机场"]}
      ]},
      {"id":"builtin.dining","name":"餐厅与咖啡","summary":"点单、结账和描述口味的实用词。","difficulty":"实用","author":"Lumen","kind":"scenario","words":[
        {"term":"reservation","meaning":"预订","phonetic":"/ˌrezəˈveɪʃn/","partOfSpeech":"n.","example":"I have a dinner reservation.","exampleTranslation":"我预订了晚餐。","tags":["餐厅"]},
        {"term":"appetizer","meaning":"开胃菜","phonetic":"/ˈæpɪtaɪzə/","partOfSpeech":"n.","example":"We ordered an appetizer first.","exampleTranslation":"我们先点了一道开胃菜。","tags":["餐厅"]},
        {"term":"beverage","meaning":"饮料","phonetic":"/ˈbevərɪdʒ/","partOfSpeech":"n.","example":"What beverage would you like?","exampleTranslation":"您想喝点什么？","tags":["餐厅"]},
        {"term":"recommend","meaning":"推荐","phonetic":"/ˌrekəˈmend/","partOfSpeech":"v.","example":"What do you recommend?","exampleTranslation":"您推荐什么？","tags":["餐厅"]},
        {"term":"spicy","meaning":"辣的","phonetic":"/ˈspaɪsi/","partOfSpeech":"adj.","example":"This dish is too spicy.","exampleTranslation":"这道菜太辣了。","tags":["餐厅"]},
        {"term":"receipt","meaning":"收据","phonetic":"/rɪˈsiːt/","partOfSpeech":"n.","example":"Could I have the receipt?","exampleTranslation":"可以给我收据吗？","tags":["餐厅"]},
        {"term":"refill","meaning":"续杯","phonetic":"/ˈriːfɪl/","partOfSpeech":"n./v.","example":"Can I get a refill?","exampleTranslation":"可以续杯吗？","tags":["餐厅"]},
        {"term":"split the bill","meaning":"AA 制；分开结账","phonetic":"/splɪt ðə bɪl/","partOfSpeech":"phrase","example":"Let us split the bill.","exampleTranslation":"我们分开结账吧。","tags":["餐厅"]}
      ]}
    ]}
    """
}
