import SwiftUI
import UIKit

// MARK: - Markdown editor
//
// A plain-text editor with a formatting bar. Formatting is stored as Markdown
// so the file stays portable: **bold**, *italic*, ==highlight==, ## heading,
// - list and `code`.

struct MarkdownEditorView: View {
    @Binding var text: String
    var onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection = NSRange(location: 0, length: 0)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                formatBar
                Divider()
                RichTextArea(text: $text, selection: $selection)
            }
            .background(LumenBackground())
            .navigationTitle("编辑正文")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave()
                        dismiss()
                    }
                }
            }
        }
    }

    private var formatBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: LumenSpacing.sm) {
                formatButton("加粗", "bold") { wrap("**", "**") }
                formatButton("斜体", "italic") { wrap("*", "*") }
                formatButton("高亮", "highlighter") { wrap("==", "==") }
                formatButton("标题", "textformat.size") { insertLinePrefix("## ") }
                formatButton("列表", "list.bullet") { insertLinePrefix("- ") }
                formatButton("引用", "text.quote") { insertLinePrefix("> ") }
                formatButton("代码", "chevron.left.forwardslash.chevron.right") {
                    wrap("`", "`")
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.vertical, LumenSpacing.sm)
        }
        .scrollIndicators(.hidden)
    }

    private func formatButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(Color.lumenInk)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Capsule().fill(Color.lumenSurfaceAlt))
        }
        .buttonStyle(.plain)
    }

    private func wrap(_ prefix: String, _ suffix: String) {
        let nsText = text as NSString
        let safeLocation = min(selection.location, nsText.length)
        let safeLength = min(selection.length, nsText.length - safeLocation)
        let range = NSRange(location: safeLocation, length: safeLength)
        let selected = nsText.substring(with: range)
        text = nsText.replacingCharacters(in: range, with: "\(prefix)\(selected)\(suffix)")
        selection = NSRange(location: safeLocation + prefix.count, length: selected.count)
    }

    private func insertLinePrefix(_ prefix: String) {
        let nsText = text as NSString
        let safeLocation = min(selection.location, nsText.length)
        let lineRange = nsText.lineRange(for: NSRange(location: safeLocation, length: 0))
        text = nsText.replacingCharacters(in: NSRange(location: lineRange.location, length: 0), with: prefix)
        selection = NSRange(location: safeLocation + prefix.count, length: 0)
    }
}

// MARK: - UIKit text area

struct RichTextArea: UIViewRepresentable {
    @Binding var text: String
    @Binding var selection: NSRange

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        view.backgroundColor = .clear
        view.textColor = UIColor(Color.lumenInk)
        view.textContainerInset = UIEdgeInsets(top: 14, left: 14, bottom: 28, right: 14)
        view.delegate = context.coordinator
        view.text = text
        view.keyboardDismissMode = .interactive
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        if view.text != text {
            view.text = text
        }
        let length = (view.text as NSString).length
        if view.selectedRange != selection, selection.location <= length {
            view.selectedRange = selection
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        private let parent: RichTextArea

        init(_ parent: RichTextArea) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            parent.selection = textView.selectedRange
        }
    }
}
