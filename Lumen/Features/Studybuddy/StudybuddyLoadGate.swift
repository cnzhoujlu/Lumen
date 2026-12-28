import SwiftData
import SwiftUI

/// Heavy Studybuddy destinations navigate immediately, then load. The source
/// page stays interactive; this gate owns the spinner, optional progress, and
/// failure state on the destination itself.
enum StudybuddyLoadKind {
    case questionBank
    case questionDetail
    case questionTree
    case magicCards
    case vocabHome
    case vocabLibrary
    case quizHistory
    case quizRecord

    var title: String {
        switch self {
        case .questionBank: return "题库"
        case .questionDetail: return "题目"
        case .questionTree: return "题目"
        case .magicCards: return "闪卡"
        case .vocabHome: return "LumenVocab"
        case .vocabLibrary: return "单词题库"
        case .quizHistory: return "全部自测"
        case .quizRecord: return "自测记录"
        }
    }

    var loadingMessage: String {
        switch self {
        case .questionBank: return "正在载入题库…"
        case .questionDetail: return "正在载入题目…"
        case .questionTree: return "正在载入题目…"
        case .magicCards: return "正在载入闪卡…"
        case .vocabHome: return "正在载入单词数据…"
        case .vocabLibrary: return "正在载入题库…"
        case .quizHistory: return "正在载入自测记录…"
        case .quizRecord: return "正在载入自测详情…"
        }
    }
}

struct StudybuddyLoadGate<Content: View>: View {
    let kind: StudybuddyLoadKind
    @ViewBuilder var content: () -> Content

    @Environment(\.modelContext) private var context
    @State private var phase: Phase = .loading
    @State private var loadedCount = 0
    @State private var totalCount = 0
    @State private var errorMessage: String?
    @State private var attempt = 0

    private enum Phase: Equatable {
        case loading
        case ready
        case failed
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                loadingView
                    .transition(.opacity)
            case .failed:
                failureView
                    .transition(.opacity)
            case .ready:
                content()
                    .transition(.opacity)
            }
        }
        .lumenAnimate(phase)
        .background(LumenBackground())
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) {
            await load()
        }
    }

    private var progressValue: Double? {
        guard totalCount > 0 else { return nil }
        return min(1, Double(loadedCount) / Double(totalCount))
    }

    private var loadingView: some View {
        VStack(spacing: LumenSpacing.lg) {
            if let progressValue {
                ProgressView(value: progressValue)
                    .progressViewStyle(.linear)
                    .tint(Color.lumenAccent)
                    .frame(maxWidth: 220)
                Text("已载入 \(loadedCount) / \(totalCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.lumenInkSecondary)
            } else {
                ProgressView()
                    .controlSize(.large)
                    .tint(Color.lumenAccent)
            }
            Text(kind.loadingMessage)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("studybuddy.loading")
        .accessibilityLabel(kind.loadingMessage)
    }

    private var failureView: some View {
        VStack(spacing: LumenSpacing.lg) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.lumenCoral)
            Text("加载失败")
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Text(errorMessage ?? "数据暂时无法读取，请重试。")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, LumenSpacing.xl)
            Button("重试") {
                errorMessage = nil
                loadedCount = 0
                totalCount = 0
                phase = .loading
                attempt += 1
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("studybuddy.loadFailed")
    }

    @MainActor
    private func load() async {
        phase = .loading
        errorMessage = nil
        loadedCount = 0
        totalCount = 0

        // Let the navigation transition land before touching the store, so the
        // source page is never blocked by the destination fetch.
        await Task.yield()
        try? await Task.sleep(nanoseconds: 30_000_000)
        guard !Task.isCancelled else { return }

        do {
            try await StudybuddyStoreWarmup.run(kind: kind, context: context) { loaded, total in
                loadedCount = loaded
                totalCount = total
            }
            guard !Task.isCancelled else { return }
            phase = .ready
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
            phase = .failed
        }
    }
}

enum StudybuddyStoreWarmup {
    @MainActor
    static func run(
        kind: StudybuddyLoadKind,
        context: ModelContext,
        progress: @escaping @MainActor (Int, Int) -> Void
    ) async throws {
        var loaded = 0
        var total = 0
        switch kind {
        case .questionBank, .questionDetail, .questionTree:
            try await warm(StudyQuestion.self, context: context, loaded: &loaded, total: &total, progress: progress)
            try await warm(Mistake.self, context: context, loaded: &loaded, total: &total, progress: progress)
            try await warm(StudyQuizRecord.self, context: context, loaded: &loaded, total: &total, progress: progress)
            if kind != .questionBank {
                try await warm(StudyQuestionFolder.self, context: context, loaded: &loaded, total: &total, progress: progress)
            }
            if kind == .questionDetail {
                try await warm(MagicCard.self, context: context, loaded: &loaded, total: &total, progress: progress)
            }
        case .magicCards:
            try await warm(MagicCard.self, context: context, loaded: &loaded, total: &total, progress: progress)
            try await warm(Course.self, context: context, loaded: &loaded, total: &total, progress: progress)
        case .vocabHome, .vocabLibrary:
            try await warm(VocabDeck.self, context: context, loaded: &loaded, total: &total, progress: progress)
            try await warm(VocabWord.self, context: context, loaded: &loaded, total: &total, progress: progress)
        case .quizHistory, .quizRecord:
            try await warm(StudyQuizRecord.self, context: context, loaded: &loaded, total: &total, progress: progress)
        }
        if total == 0 {
            progress(0, 0)
        }
    }

    @MainActor
    private static func warm<T: PersistentModel>(
        _ type: T.Type,
        context: ModelContext,
        loaded: inout Int,
        total: inout Int,
        progress: @MainActor (Int, Int) -> Void,
        batchSize: Int = 80
    ) async throws {
        let count = try context.fetchCount(FetchDescriptor<T>())
        total += count
        progress(loaded, total)

        var offset = 0
        while offset < count {
            try Task.checkCancellation()
            var descriptor = FetchDescriptor<T>()
            descriptor.fetchLimit = batchSize
            descriptor.fetchOffset = offset
            let batch = try context.fetch(descriptor)
            let advanced = batch.isEmpty ? batchSize : batch.count
            offset += advanced
            loaded += min(advanced, max(count - (offset - advanced), 0))
            progress(loaded, total)
            await Task.yield()
            if batch.isEmpty { break }
        }
    }
}
