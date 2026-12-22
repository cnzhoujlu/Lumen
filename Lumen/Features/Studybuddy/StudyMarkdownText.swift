import SwiftUI
import Foundation

/// Markdown renderer for Studybuddy question fields. Images are stored and
/// displayed by the question media section, so only their Markdown references
/// are stripped from the text body.
struct StudyMarkdownText: View {
    let markdown: String

    private static let imageRegex = try? NSRegularExpression(
        pattern: #"!\[[^\]]*\]\([^)]*\)"#
    )

    var body: some View {
        MarkdownText(markdown: Self.strippingImages(markdown))
    }

    static func strippingImages(_ text: String) -> String {
        guard let imageRegex, !text.isEmpty else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return imageRegex.stringByReplacingMatches(
            in: text,
            options: [],
            range: range,
            withTemplate: ""
        )
    }
}
