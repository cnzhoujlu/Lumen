import Foundation
import UIKit
import UniformTypeIdentifiers

/// All imported files are copied into the app container. Nothing points back to
/// the user's original location, so a picker revocation cannot break the library.
enum LumenFiles {
    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Lumen", isDirectory: true)
    }

    static var resources: URL { root.appendingPathComponent("Resources", isDirectory: true) }
    static var mistakes: URL { root.appendingPathComponent("Mistakes", isDirectory: true) }
    static var attachments: URL { root.appendingPathComponent("Attachments", isDirectory: true) }
    static var backgrounds: URL { root.appendingPathComponent("Backgrounds", isDirectory: true) }
    static var cinePosters: URL { root.appendingPathComponent("CinePosters", isDirectory: true) }
    static var magicCards: URL { root.appendingPathComponent("MagicCards", isDirectory: true) }
    static var caloriePhotos: URL { root.appendingPathComponent("CaloriePhotos", isDirectory: true) }
    static var tripCovers: URL { root.appendingPathComponent("TripCovers", isDirectory: true) }
    static var tripPhotos: URL { root.appendingPathComponent("TripPhotos", isDirectory: true) }

    static func ensureDirectories() {
        for directory in [root, resources, mistakes, attachments, backgrounds, cinePosters, magicCards, caloriePhotos, tripCovers, tripPhotos] {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    static func resourceURL(_ fileName: String) -> URL {
        resources.appendingPathComponent(fileName)
    }

    static func mistakeImageURL(_ fileName: String) -> URL {
        mistakes.appendingPathComponent(fileName)
    }

    /// Question images live in the MagicCards asset directory, while manually
    /// created mistake images live in Mistakes. Resolve either location.
    static func studyImageURL(_ fileName: String) -> URL {
        let magic = magicURL(fileName)
        if FileManager.default.fileExists(atPath: magic.path) { return magic }
        let mistake = mistakeImageURL(fileName)
        if FileManager.default.fileExists(atPath: mistake.path) { return mistake }
        return magic
    }

    /// Copies a security-scoped file into the library and returns its stored name
    /// and size. The caller owns the returned name.
    @discardableResult
    static func importFile(from url: URL, preferredName: String? = nil) throws -> (fileName: String, size: Int64) {
        ensureDirectories()

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        var name = preferredName ?? url.lastPathComponent
        if name.isEmpty { name = "未命名文件" }

        var destination = resources.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: destination.path) {
            let base = (name as NSString).deletingPathExtension
            let ext = (name as NSString).pathExtension
            name = "\(base)-\(UUID().uuidString.prefix(6))" + (ext.isEmpty ? "" : ".\(ext)")
            destination = resources.appendingPathComponent(name)
        }

        try FileManager.default.copyItem(at: url, to: destination)
        let attributes = try? FileManager.default.attributesOfItem(atPath: destination.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        return (name, size)
    }

    static func deleteResource(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: resourceURL(fileName))
    }

    @discardableResult
    static func saveImage(_ image: UIImage, name: String? = nil) -> String? {
        ensureDirectories()
        let fileName = name ?? "mistake-\(UUID().uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.86) else { return nil }
        do {
            try data.write(to: mistakeImageURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteMistakeImage(named fileName: String) {
        try? FileManager.default.removeItem(at: mistakeImageURL(fileName))
    }

    static func attachmentImageURL(_ fileName: String) -> URL {
        attachments.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveAttachmentImage(_ image: UIImage, name: String? = nil) -> String? {
        ensureDirectories()
        let fileName = name ?? "attachment-\(UUID().uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.84) else { return nil }
        do {
            try data.write(to: attachmentImageURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func backgroundURL(_ fileName: String) -> URL {
        backgrounds.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveBackgroundImage(_ image: UIImage) -> String? {
        ensureDirectories()
        let fileName = "timeline-background-\(UUID().uuidString.prefix(8)).jpg"
        guard let data = image.jpegData(compressionQuality: 0.9) else { return nil }
        do {
            try data.write(to: backgroundURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteBackgroundImage(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: backgroundURL(fileName))
    }

    static func cinePosterURL(_ fileName: String) -> URL {
        cinePosters.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveCinePoster(_ image: UIImage, name: String? = nil) -> String? {
        ensureDirectories()
        let fileName = name ?? "cine-poster-\(UUID().uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.86) else { return nil }
        do {
            try data.write(to: cinePosterURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteCinePoster(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: cinePosterURL(fileName))
    }

    static func magicURL(_ fileName: String) -> URL {
        magicCards.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveMagicFile(data: Data, name: String) -> String? {
        ensureDirectories()
        let ext = (name as NSString).pathExtension
        let fileName = "\(UUID().uuidString)" + (ext.isEmpty ? "" : ".\(ext)")
        do {
            try data.write(to: magicURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    /// Saves a synced/AI-imported flashcard asset while keeping a readable
    /// basename. A short suffix is appended only when a name is already taken.
    @discardableResult
    static func saveMagicFile(data: Data, preferredName: String) -> String? {
        ensureDirectories()
        let base = (preferredName as NSString).lastPathComponent
        let ext = (base as NSString).pathExtension.lowercased()
        let stem = (base as NSString).deletingPathExtension.reduce(into: "") { result, character in
            if character.isLetter || character.isNumber || character == "-" || character == "_" {
                result.append(character)
            }
        }
        let safeStem = stem.isEmpty ? "file" : stem
        var fileName = safeStem + (ext.isEmpty ? "" : ".\(ext)")
        if FileManager.default.fileExists(atPath: magicURL(fileName).path) {
            let suffix = UUID().uuidString.prefix(6)
            fileName = "\(safeStem)-\(suffix)" + (ext.isEmpty ? "" : ".\(ext)")
        }
        do {
            try data.write(to: magicURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteMagicFile(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: magicURL(fileName))
    }

    // MARK: Calorie photos

    static func caloriePhotoURL(_ fileName: String) -> URL {
        caloriePhotos.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveCalorieImage(_ image: UIImage, name: String? = nil) -> String? {
        ensureDirectories()
        let fileName = name ?? "calorie-\(UUID().uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.74) else { return nil }
        do {
            try data.write(to: caloriePhotoURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteCalorieImage(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: caloriePhotoURL(fileName))
    }

    // MARK: Trips

    static func tripCoverURL(_ fileName: String) -> URL {
        tripCovers.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveTripCoverImage(_ image: UIImage) -> String? {
        ensureDirectories()
        let fileName = "trip-cover-\(UUID().uuidString.prefix(8)).jpg"
        guard let data = image.jpegData(compressionQuality: 0.86) else { return nil }
        do {
            try data.write(to: tripCoverURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteTripCoverImage(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: tripCoverURL(fileName))
    }

    static func tripPhotoURL(_ fileName: String) -> URL {
        tripPhotos.appendingPathComponent(fileName)
    }

    @discardableResult
    static func saveTripPhoto(_ image: UIImage) -> String? {
        ensureDirectories()
        let fileName = "trip-photo-\(UUID().uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.84) else { return nil }
        do {
            try data.write(to: tripPhotoURL(fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func deleteTripPhoto(named fileName: String) {
        guard !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: tripPhotoURL(fileName))
    }

    static func text(for fileName: String) -> String? {
        guard !fileName.isEmpty else { return nil }
        return try? String(contentsOf: resourceURL(fileName), encoding: .utf8)
    }

    static func writeText(_ text: String, to fileName: String) throws {
        try text.write(to: resourceURL(fileName), atomically: true, encoding: .utf8)
    }
}

// MARK: - File kinds

enum ResourceKind: String, CaseIterable {
    case pdf, office, image, audio, video, markdown, code, text, archive, other

    var label: String {
        switch self {
        case .pdf: return "PDF"
        case .office: return "Office"
        case .image: return "图片"
        case .audio: return "音频"
        case .video: return "视频"
        case .markdown: return "Markdown"
        case .code: return "代码"
        case .text: return "文本"
        case .archive: return "压缩包"
        case .other: return "文件"
        }
    }

    var symbol: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .office: return "doc.text"
        case .image: return "photo"
        case .audio: return "waveform"
        case .video: return "play.rectangle"
        case .markdown: return "text.badge.checkmark"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .text: return "text.alignleft"
        case .archive: return "archivebox"
        case .other: return "doc"
        }
    }

    var isTextEditable: Bool {
        switch self {
        case .markdown, .code, .text: return true
        default: return false
        }
    }

    static func kind(forMime mime: String, fileName: String) -> ResourceKind {
        let ext = (fileName as NSString).pathExtension.lowercased()
        let m = mime.lowercased()

        if m.contains("pdf") || ext == "pdf" { return .pdf }
        if m.contains("word") || m.contains("excel") || m.contains("powerpoint")
            || m.contains("officedocument") || ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key"].contains(ext) {
            return .office
        }
        if m.hasPrefix("image/") || ["png", "jpg", "jpeg", "heic", "gif", "webp", "tiff"].contains(ext) { return .image }
        if m.hasPrefix("audio/") || ["mp3", "wav", "m4a", "aac", "flac", "ogg"].contains(ext) { return .audio }
        if m.hasPrefix("video/") || ["mp4", "mov", "m4v", "avi", "mkv"].contains(ext) { return .video }
        if ["md", "markdown", "mdown"].contains(ext) { return .markdown }
        if ["swift", "kt", "java", "py", "js", "ts", "c", "cpp", "h", "hpp", "go", "rs", "rb", "php", "sh", "sql", "json", "yml", "yaml", "html", "css"].contains(ext) {
            return .code
        }
        if ["txt", "log", "csv", "rtf"].contains(ext) || m.hasPrefix("text/") { return .text }
        if ["zip", "rar", "7z", "tar", "gz"].contains(ext) { return .archive }
        return .other
    }
}

extension StudyResource {
    var kind: ResourceKind {
        ResourceKind.kind(forMime: mimeType, fileName: fileName.isEmpty ? displayName : fileName)
    }

    var fileURL: URL? {
        guard !fileName.isEmpty else { return nil }
        let url = LumenFiles.resourceURL(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
