import SwiftUI
import SwiftData
import UIKit

// MARK: - Files opened from the system document picker / "Open in Lumen"

enum PendingDocumentKind {
    case json
    case image
    case other
}

struct PendingDocument: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
    let kind: PendingDocumentKind
}

final class DocumentImportCoordinator: ObservableObject {
    static let shared = DocumentImportCoordinator()
    @Published var pending: PendingDocument?

    func handle(_ url: URL) {
        guard url.isFileURL else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        let ext = url.pathExtension.lowercased()
        let kind: PendingDocumentKind
        if ext == "json" {
            kind = .json
        } else if ["png", "jpg", "jpeg", "heic", "webp", "gif"].contains(ext) {
            kind = .image
        } else {
            kind = .other
        }
        pending = PendingDocument(name: url.lastPathComponent, data: data, kind: kind)
    }
}

struct DocumentImportSheet: View {
    let document: PendingDocument
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if document.kind == .image, let image = UIImage(data: document.data) {
                NavigationStack {
                    ScreenshotImportView(initialImage: image)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { dismiss() }
                            }
                        }
                }
            } else {
                NavigationStack {
                    VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                        HStack {
                            Image(systemName: document.kind == .json ? "curlybraces" : "doc")
                                .font(.title2)
                                .foregroundStyle(Color.lumenAccent)
                            Text(document.name).font(.headline).lineLimit(1)
                        }
                        if document.kind == .json {
                            Text("检测到 JSON 文件，请选择导入方式。")
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                            Button {
                                importCards()
                            } label: {
                                Label("导入卡片", systemImage: "rectangle.stack.badge.plus")
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.lumenViolet)
                            Button {
                                importEvents()
                            } label: {
                                Label("导入事件", systemImage: "calendar.badge.plus")
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Text("这个文件暂不支持直接导入。")
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        if let errorMessage {
                            Text(errorMessage).font(.caption).foregroundStyle(Color.lumenCoral)
                        }
                        Spacer()
                    }
                    .padding(LumenSpacing.lg)
                    .navigationTitle("用 Lumen 打开")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { dismiss() }
                        }
                    }
                }
            }
        }
    }

    private func importCards() {
        guard let text = String(data: document.data, encoding: .utf8) else { return }
        do {
            let cards = try MagicCardAIParser.parse(text)
            guard !cards.isEmpty else { throw MagicImportError.message("没有可用卡片。") }
            for card in cards { context.insert(card) }
            try? context.save()
            toast.show("已导入 \(cards.count) 张卡片")
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "JSON 解析失败"
        }
    }

    private func importEvents() {
        guard let text = String(data: document.data, encoding: .utf8) else { return }
        do {
            let drafts = try PromptImportParser.parse(text).drafts
            guard !drafts.isEmpty else { throw PromptImportError.message("没有可导入的事件。") }
            for draft in drafts {
                let course = (try? context.fetch(FetchDescriptor<Course>()))?.first { $0.name == draft.courseName }
                switch draft.kind {
                case .assignment:
                    context.insert(Assignment(title: draft.title, courseName: draft.courseName, dueDate: draft.dueDate, dueMinute: draft.dueMinute, notes: draft.notes, course: course))
                case .exam:
                    context.insert(Exam(title: draft.title, courseName: draft.courseName, date: draft.dueDate, startMinute: draft.dueMinute, endMinute: draft.endMinute ?? draft.dueMinute + 90, location: draft.location, notes: draft.notes, course: course))
                case .notice:
                    context.insert(Notice(title: draft.title, summary: draft.notes, deadlineDate: draft.dueDate, deadlineMinute: draft.dueMinute))
                case .schedule:
                    context.insert(ScheduleItem(title: draft.title, date: draft.dueDate, startMinute: draft.dueMinute, endMinute: draft.endMinute ?? draft.dueMinute + 60, location: draft.location, notes: draft.notes))
                case .course:
                    break
                }
            }
            try? context.save()
            toast.show("已导入 \(drafts.count) 条事件")
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "JSON 解析失败"
        }
    }
}
