import SwiftUI
import Foundation
import WebKit

/// Renders an SVG cover inside a transparent, non-interactive web view.
///
/// Desktop Studybuddy can store an AI-generated SVG as a flashcard cover. The
/// SVG is self-contained, so disabling JavaScript and loading it as a data URL
/// keeps it inert while still supporting gradients, filters and paths.
struct MagicSVGBackground: UIViewRepresentable {
    let svg: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.isUserInteractionEnabled = false
        context.coordinator.load(svg, into: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.load(svg, into: webView)
    }

    final class Coordinator {
        private var loadedSVG: String?

        func load(_ svg: String, into webView: WKWebView) {
            guard loadedSVG != svg else { return }
            loadedSVG = svg
            let base64 = Data(svg.utf8).base64EncodedString()
            let html = """
            <!doctype html>
            <html>
            <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
            <style>
            html, body { margin: 0; padding: 0; width: 100%; height: 100%; overflow: hidden; background: transparent; }
            img { display: block; width: 100%; height: 100%; object-fit: cover; }
            </style>
            </head>
            <body><img src="data:image/svg+xml;base64,\(base64)" alt=""></body>
            </html>
            """
            webView.loadHTMLString(html, baseURL: nil)
        }
    }
}

enum MagicBackgroundPalette {
    private static let presets: [String: [String]] = [
        "math": ["#f7a45f", "#eb6b3b"],
        "science": ["#6f8ff7", "#5b5bd6"],
        "humanities": ["#e77a8f", "#f0a35e"],
        "language": ["#2fa38b", "#20708f"],
        "cs": ["#a875ff", "#6f4bd8"],
        "biology": ["#3b82f6", "#21b4c7"],
    ]

    static func color(hex: String) -> Color? {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let raw = UInt32(value, radix: 16) else { return nil }
        return Color(hex: raw)
    }

    static func colors(for card: MagicCard) -> [Color] {
        if card.backgroundKind != "preset", let first = color(hex: card.backgroundColor1) {
            return [first, color(hex: card.backgroundColor2) ?? first]
        }
        if card.backgroundKind == "preset",
           let preset = presets[card.backgroundValue],
           let first = color(hex: preset[0]),
           let second = color(hex: preset[1]) {
            return [first, second]
        }
        switch card.backgroundValue {
        case "mint": return [Color.lumenMint, Color.lumenAccent]
        case "violet": return [Color.lumenViolet, Color.lumenAccent]
        case "amber": return [Color.lumenAmber, Color.lumenCoral]
        case "coral": return [Color.lumenCoral, Color.lumenAmber]
        default: return [Color.lumenAccent, Color.lumenViolet]
        }
    }

    static func points(angle: Int) -> (UnitPoint, UnitPoint) {
        let radians = Double(angle) * .pi / 180
        let dx = cos(radians) * 0.5
        let dy = sin(radians) * 0.5
        return (UnitPoint(x: 0.5 - dx, y: 0.5 - dy), UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}
