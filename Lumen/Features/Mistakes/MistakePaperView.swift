import SwiftUI
import SwiftData
import PDFKit
import UIKit

// MARK: - Mistake paper
//
// Builds an A4 PDF from the mistake book. Text-first layout: stem, options,
// writing space, optional answer key. Sharing uses the system share sheet.

struct MistakePaperView: View {
    @Query(sort: \Mistake.createdAt, order: .reverse) private var mistakes: [Mistake]

    @State private var title = "错题练习卷"
    @State private var includeAnswers = true
    @State private var count = 10
    @State private var paperURL: URL?
    @State private var generating = false

    private let pageSize = CGSize(width: 595, height: 842) // A4 at 72 dpi
    private let margin: CGFloat = 48

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                configCard

                if let paperURL {
                    PDFPreview(url: paperURL)
                        .frame(height: 420)
                        .clipShape(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                        )
                        .accessibilityIdentifier("paper.preview")

                    ShareLink(item: paperURL) {
                        Label("分享 / 打印 PDF", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .accessibilityIdentifier("paper.share")
                } else {
                    LumenEmptyState(
                        title: mistakes.isEmpty ? "还没有错题" : "还没有生成试卷",
                        message: mistakes.isEmpty ? "先去错题本录入几道题。" : "点击右上角生成 A4 试卷。",
                        systemImage: "doc.text"
                    )
                    .lumenCard()
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("组卷")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("生成") { generate() }
                    .disabled(mistakes.isEmpty || generating)
            }
        }
        .onAppear {
            if paperURL == nil, !mistakes.isEmpty {
                count = min(count, mistakes.count)
                generate()
            }
        }
    }

    private var configCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            TextField("试卷标题", text: $title)
                .textFieldStyle(.roundedBorder)

            Stepper(value: $count, in: 1...max(mistakes.count, 1)) {
                LabeledContent("题目数量", value: "\(min(count, mistakes.count)) / \(mistakes.count)")
            }

            Toggle("附答案页", isOn: $includeAnswers)
                .tint(Color.lumenAccent)
        }
        .lumenCard()
    }

    // MARK: PDF

    private func generate() {
        generating = true
        defer { generating = false }

        let items = Array(mistakes.prefix(max(1, count)))
        guard !items.isEmpty else { return }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LumenPaper-\(UUID().uuidString.prefix(6)).pdf")

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        var cursor: CGFloat = margin

        func newPage(_ context: UIGraphicsPDFRendererContext) {
            context.beginPage()
            cursor = margin
        }

        func textHeight(_ text: String, font: UIFont, width: CGFloat) -> CGFloat {
            let attributes: [NSAttributedString.Key: Any] = [.font: font]
            return (text as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin],
                attributes: attributes,
                context: nil
            ).height
        }

        func draw(_ text: String, font: UIFont, color: UIColor = .black, spacing: CGFloat = 8) {
            let width = pageSize.width - margin * 2
            let height = max(textHeight(text, font: font, width: width), font.lineHeight)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            (text as NSString).draw(
                with: CGRect(x: margin, y: cursor, width: width, height: height + 2),
                options: [.usesLineFragmentOrigin],
                attributes: attributes,
                context: nil
            )
            cursor += height + spacing
        }

        do {
            try renderer.writePDF(to: url) { context in
                context.beginPage()

                draw(title.isEmpty ? "错题练习卷" : title, font: .systemFont(ofSize: 22, weight: .bold), spacing: 6)
                let meta = "\(Date().formatted(date: .abbreviated, time: .shortened)) · 共 \(items.count) 题 · \(includeAnswers ? "含答案" : "不含答案")"
                draw(meta, font: .systemFont(ofSize: 10), color: .darkGray, spacing: 18)
                draw(String(repeating: "—", count: 40), font: .systemFont(ofSize: 8), color: .lightGray, spacing: 14)

                let bodyFont = UIFont.systemFont(ofSize: 12)
                let optionFont = UIFont.systemFont(ofSize: 11)

                for (index, mistake) in items.enumerated() {
                    let needed = textHeight(mistake.stem, font: bodyFont, width: pageSize.width - margin * 2)
                        + CGFloat(mistake.options.count) * 16 + 90
                    if cursor + needed > pageSize.height - margin {
                        newPage(context)
                    }

                    draw("\(index + 1). \(mistake.stem)", font: bodyFont, spacing: 6)
                    for (optionIndex, option) in mistake.options.enumerated() {
                        let letter = String(UnicodeScalar(UInt8(65 + min(optionIndex, 25))))
                        draw("\(letter). \(option)", font: optionFont, spacing: 4)
                    }
                    draw("答：____________________________________________", font: optionFont, color: .darkGray, spacing: 6)
                    draw("", font: .systemFont(ofSize: 8), spacing: 10)
                }

                if includeAnswers {
                    newPage(context)
                    draw("答案与解析", font: .systemFont(ofSize: 18, weight: .bold), spacing: 12)
                    for (index, mistake) in items.enumerated() {
                        let answer = mistake.answer.isEmpty ? "未填写" : mistake.answer
                        var line = "\(index + 1). \(answer)"
                        if !mistake.explanation.isEmpty {
                            line += "\n\(mistake.explanation)"
                        }
                        let needed = textHeight(line, font: optionFont, width: pageSize.width - margin * 2) + 10
                        if cursor + needed > pageSize.height - margin {
                            newPage(context)
                        }
                        draw(line, font: optionFont, spacing: 8)
                    }
                }
            }
            paperURL = url
        } catch {
            paperURL = nil
        }
    }
}

// MARK: - PDF preview

struct PDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
