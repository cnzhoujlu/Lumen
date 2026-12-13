import Foundation
import SwiftData
import Combine
#if canImport(SQLite3)
import SQLite3
#endif

struct ECDictionaryEntry: Identifiable, Equatable {
    var id: String { word }
    let word: String
    let phonetic: String
    let definition: String
    let translation: String
    let pos: String
    let tags: [String]
    let collins: Int
    let oxford: Int
    let bnc: Int
    let frq: Int
    let exchange: String

    var meanings: [String] {
        translation
            .replacingOccurrences(of: "\\n", with: "\n")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var displayMeaning: String {
        meanings.prefix(3).joined(separator: "；")
    }

    var displayPOS: String {
        let map = ["n": "n.", "v": "v.", "a": "adj.", "r": "adv.", "j": "adj.", "c": "conj.", "i": "prep.", "p": "pron.", "m": "num."]
        return pos.split(separator: "/").compactMap { part in
            let code = part.split(separator: ":").first.map(String.init) ?? ""
            return map[code]
        }.uniqued().joined(separator: " / ")
    }

    func asVocabWord() -> VocabWord {
        VocabWord(
            term: word,
            meaning: displayMeaning,
            phonetic: phonetic,
            partOfSpeech: displayPOS,
            tags: tags
        )
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

/// The app ships the compact ECDICT CSV. A local SQLite index is generated on
/// first use. A larger, complete SQLite dictionary can be downloaded later;
/// its remote URL is intentionally not wired yet.
@MainActor
final class ECDictionary: ObservableObject {
    enum State: Equatable {
        case idle
        case preparing(Double)
        case ready
        case unavailable
        case downloading(Double)
        case failed(String)
    }

    static let shared = ECDictionary()
    static let fullDictionaryURL: URL? = URL(string: "https://kronoszhou.com/ECDICT-full.sqlite")

    @Published private(set) var state: State = .idle
    private(set) var activeDatabaseURL: URL?
    private var isPreparing = false

    #if canImport(SQLite3)
    private var database: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    #endif

    private init() {}

    var isReady: Bool {
        if case .ready = state { return true }
        return false
    }

    var isBusy: Bool {
        switch state {
        case .preparing(_), .downloading(_): return true
        default: return false
        }
    }

    var statusText: String {
        switch state {
        case .idle: return "尚未加载"
        case .preparing(let progress): return "正在建立词典索引 \(Int(progress * 100))%"
        case .ready: return activeDatabaseURL == Self.fullDatabaseURL ? "完整版词库已就绪" : "内置 CSV 词典已就绪"
        case .unavailable: return "词典暂不可用"
        case .downloading(_): return "正在下载完整词库…"
        case .failed(let message): return message
        }
    }

    func prepare() async {
        guard !isReady, !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }
        if openExistingDatabase() {
            state = .ready
            return
        }
        guard let csvURL = Bundle.main.url(forResource: "ECDICT", withExtension: "csv") else {
            state = .unavailable
            return
        }
        state = .preparing(0)
        // Build into a scratch file and only publish it once complete, so an
        // interrupted import can never be mistaken for a usable dictionary.
        let target = Self.baseBuildURL
        do {
            try await Task.detached(priority: .userInitiated) {
                try ECDictionaryBuilder.build(csvURL: csvURL, databaseURL: target) { progress in
                    Task { @MainActor in
                        self.state = .preparing(progress)
                    }
                }
            }.value
            let destination = Self.baseDatabaseURL
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: target, to: destination)
            if openExistingDatabase() {
                state = .ready
            } else {
                state = .failed("词典索引建立失败")
            }
        } catch {
            try? FileManager.default.removeItem(at: target)
            state = .failed("词典准备失败：\(error.localizedDescription)")
        }
    }

    func downloadFullDictionary() async {
        guard !isPreparing else { return }
        if case .downloading = state { return }
        guard let remote = Self.fullDictionaryURL else {
            state = .failed("完整词库地址尚未配置，暂时只能使用内置 CSV 词库")
            return
        }
        state = .downloading(0)
        do {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForResource = 900
            let session = URLSession(configuration: configuration)
            let (temporary, response) = try await session.download(from: remote)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                state = .failed("完整词库下载失败")
                return
            }
            let destination = Self.fullDatabaseURL
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: temporary, to: destination)
            closeDatabase()
            if openDatabase(at: destination) {
                try? FileManager.default.removeItem(at: Self.baseDatabaseURL)
                state = .ready
            } else {
                try? FileManager.default.removeItem(at: destination)
                state = .failed("下载的完整词库无法读取")
            }
        } catch {
            state = .failed("完整词库下载失败：\(error.localizedDescription)")
        }
    }

    func lookup(_ raw: String) -> ECDictionaryEntry? {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        if let exact = rows(sql: "SELECT word,phonetic,definition,translation,pos,tag,collins,oxford,bnc,frq,exchange FROM stardict WHERE word = ? COLLATE NOCASE LIMIT 1", arguments: [query]).first {
            return exact
        }
        let stripped = String(query.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !stripped.isEmpty else { return nil }
        return rows(
            sql: "SELECT word,phonetic,definition,translation,pos,tag,collins,oxford,bnc,frq,exchange FROM stardict WHERE sw >= ? AND sw < ? COLLATE NOCASE LIMIT 1",
            arguments: [stripped, stripped + "\u{FFFF}"]
        ).first
    }

    func search(_ raw: String, limit: Int = 20) -> [ECDictionaryEntry] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return rows(
            sql: "SELECT word,phonetic,definition,translation,pos,tag,collins,oxford,bnc,frq,exchange FROM stardict WHERE word >= ? AND word < ? COLLATE NOCASE ORDER BY word COLLATE NOCASE LIMIT ?",
            arguments: [query, query + "\u{FFFF}", String(limit)]
        )
    }

    private static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        var directory = base.appendingPathComponent("LumenDictionary", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        return directory
    }

    static var baseDatabaseURL: URL { supportDirectory.appendingPathComponent("ECDICT-base.sqlite") }
    static var baseBuildURL: URL { supportDirectory.appendingPathComponent("ECDICT-base.building.sqlite") }
    static var fullDatabaseURL: URL { supportDirectory.appendingPathComponent("ECDICT-full.sqlite") }

    @discardableResult
    private func openExistingDatabase() -> Bool {
        try? FileManager.default.removeItem(at: Self.baseBuildURL)
        for url in [Self.fullDatabaseURL, Self.baseDatabaseURL] where FileManager.default.fileExists(atPath: url.path) {
            if openDatabase(at: url) { return true }
        }
        return false
    }

    @discardableResult
    private func openDatabase(at url: URL) -> Bool {
        closeDatabase()
        #if canImport(SQLite3)
        if sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK {
            var statement: OpaquePointer?
            if sqlite3_prepare_v2(database, "SELECT count(*) FROM stardict LIMIT 1", -1, &statement, nil) == SQLITE_OK {
                let hasRows = sqlite3_step(statement) == SQLITE_ROW && sqlite3_column_int(statement, 0) > 100000
                sqlite3_finalize(statement)
                if hasRows {
                    activeDatabaseURL = url
                    return true
                }
            }
            closeDatabase()
            return false
        }
        closeDatabase()
        #endif
        return false
    }

    private func closeDatabase() {
        #if canImport(SQLite3)
        if let database { sqlite3_close(database) }
        database = nil
        activeDatabaseURL = nil
        #endif
    }

    #if canImport(SQLite3)
    private func rows(sql: String, arguments: [String]) -> [ECDictionaryEntry] {
        guard let database else { return [] }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        for (index, argument) in arguments.enumerated() {
            argument.withCString { pointer in
                _ = sqlite3_bind_text(statement, Int32(index + 1), pointer, -1, transient)
            }
        }
        var result: [ECDictionaryEntry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let word = text(statement, 0)
            if word.isEmpty { continue }
            result.append(ECDictionaryEntry(
                word: word,
                phonetic: text(statement, 1),
                definition: text(statement, 2).replacingOccurrences(of: "\\n", with: "\n"),
                translation: text(statement, 3).replacingOccurrences(of: "\\n", with: "\n"),
                pos: text(statement, 4),
                tags: text(statement, 5).split(separator: " ").map(String.init),
                collins: Int(sqlite3_column_int(statement, 6)),
                oxford: Int(sqlite3_column_int(statement, 7)),
                bnc: Int(sqlite3_column_int(statement, 8)),
                frq: Int(sqlite3_column_int(statement, 9)),
                exchange: text(statement, 10)
            ))
        }
        return result
    }

    private func text(_ statement: OpaquePointer?, _ index: Int32) -> String {
        guard let statement, let value = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: value)
    }
    #else
    private func rows(sql: String, arguments: [String]) -> [ECDictionaryEntry] { [] }
    #endif
}

#if canImport(SQLite3)
private enum ECDictionaryBuilder {
    static func build(csvURL: URL, databaseURL: URL, progress: @escaping (Double) -> Void) throws {
        try? FileManager.default.removeItem(at: databaseURL)
        var database: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &database, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            throw DictionaryBuildError.openFailed
        }
        defer { sqlite3_close(database) }
        sqlite3_exec(database, "PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF; PRAGMA page_size=8192;", nil, nil, nil)
        sqlite3_exec(database, """
        CREATE TABLE stardict (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          word TEXT NOT NULL COLLATE NOCASE UNIQUE,
          sw TEXT NOT NULL COLLATE NOCASE,
          phonetic TEXT, definition TEXT, translation TEXT, pos TEXT,
          collins INTEGER DEFAULT 0, oxford INTEGER DEFAULT 0, tag TEXT,
          bnc INTEGER, frq INTEGER, exchange TEXT, detail TEXT, audio TEXT
        );
        """, nil, nil, nil)

        let handle = try FileHandle(forReadingFrom: csvURL)
        defer { try? handle.close() }
        let attributes = try? FileManager.default.attributesOfItem(atPath: csvURL.path)
        let totalBytes = (attributes?[.size] as? NSNumber)?.doubleValue ?? 1
        var readBytes = 0.0
        var buffer = Data()
        var rows: [(String, String, String, String, String, String, String, Int, Int, Int, Int, String, String, String)] = []
        var headerSkipped = false
        var statement: OpaquePointer?
        sqlite3_prepare_v2(database, "INSERT OR IGNORE INTO stardict(word,sw,phonetic,definition,translation,pos,collins,oxford,tag,bnc,frq,exchange,detail,audio) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)", -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

        func flush() {
            guard !rows.isEmpty else { return }
            sqlite3_exec(database, "BEGIN", nil, nil, nil)
            for row in rows {
                sqlite3_reset(statement)
                bind(statement, 1, row.0, transient)
                bind(statement, 2, row.1, transient)
                bind(statement, 3, row.2, transient)
                bind(statement, 4, row.3, transient)
                bind(statement, 5, row.4, transient)
                bind(statement, 6, row.5, transient)
                sqlite3_bind_int(statement, 7, Int32(row.7))
                sqlite3_bind_int(statement, 8, Int32(row.8))
                bind(statement, 9, row.6, transient)
                sqlite3_bind_int(statement, 10, Int32(row.9))
                sqlite3_bind_int(statement, 11, Int32(row.10))
                bind(statement, 12, row.11, transient)
                bind(statement, 13, row.12, transient)
                bind(statement, 14, row.13, transient)
                sqlite3_step(statement)
            }
            sqlite3_exec(database, "COMMIT", nil, nil, nil)
            rows.removeAll(keepingCapacity: true)
        }

        while let chunk = try handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            buffer.append(chunk)
            readBytes += Double(chunk.count)
            var start = buffer.startIndex
            while let newline = buffer[start...].firstIndex(of: 0x0A) {
                let line = String(decoding: buffer[start..<newline], as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
                start = buffer.index(after: newline)
                if !headerSkipped { headerSkipped = true; continue }
                let fields = parseCSVLine(line)
                guard fields.count >= 1, !fields[0].isEmpty else { continue }
                func field(_ index: Int) -> String { index < fields.count ? fields[index] : "" }
                let word = field(0)
                let sw = word.lowercased().filter { $0.isLetter || $0.isNumber }
                rows.append((word, sw, field(1), field(2), field(3), field(4), field(7), Int(field(5)) ?? 0, Int(field(6)) ?? 0, Int(field(8)) ?? 0, Int(field(9)) ?? 0, field(10), field(11), field(12)))
                if rows.count >= 4000 {
                    flush()
                    progress(min(0.98, readBytes / totalBytes))
                }
            }
            buffer = Data(buffer[start...])
        }
        flush()
        // Build indexes once the bulk insert is finished: maintaining them
        // row by row makes the first-run import several times slower. The
        // UNIQUE(word) constraint already provides the NOCASE word index.
        sqlite3_exec(database, "CREATE INDEX IF NOT EXISTS stardict_sw ON stardict(sw COLLATE NOCASE, word COLLATE NOCASE);", nil, nil, nil)
        sqlite3_exec(database, "ANALYZE", nil, nil, nil)
        progress(1)
    }

    private static func bind(_ statement: OpaquePointer?, _ index: Int32, _ value: String, _ transient: sqlite3_destructor_type) {
        value.withCString { _ = sqlite3_bind_text(statement, index, $0, -1, transient) }
    }

    private static func parseCSVLine(_ line: String) -> [String] {
        var fields: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = line.makeIterator()
        var pending: Character?
        while let character = pending ?? iterator.next() {
            pending = nil
            if character == "\"" {
                if inQuotes, let next = iterator.next() {
                    if next == "\"" {
                        field.append("\"")
                    } else {
                        inQuotes = false
                        pending = next
                    }
                } else {
                    inQuotes.toggle()
                }
            } else if character == ",", !inQuotes {
                fields.append(field)
                field = ""
            } else {
                field.append(character)
            }
        }
        fields.append(field)
        return fields
    }
}

private enum DictionaryBuildError: LocalizedError {
    case openFailed
    var errorDescription: String? { "无法创建词典数据库" }
}
#endif
