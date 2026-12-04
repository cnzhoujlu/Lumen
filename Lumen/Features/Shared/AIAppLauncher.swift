import UIKit

/// Opens known AI apps by native URL scheme, then falls back to the App Store
/// app (never a mobile web chat page).
enum AIApp: String, CaseIterable, Hashable {
    case deepseek
    case workbuddy
    case doubao

    var name: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .workbuddy: return "WorkBuddy"
        case .doubao: return "豆包"
        }
    }

    var schemes: [String] {
        switch self {
        case .deepseek: return ["deepseek://", "deepseekapp://"]
        case .workbuddy: return ["workbuddy://", "workbuddyapp://"]
        case .doubao: return ["doubao://", "doubaoapp://"]
        }
    }

    var storeURL: URL {
        switch self {
        case .deepseek: return URL(string: "itms-apps://apps.apple.com/app/id6737597349")!
        case .workbuddy: return URL(string: "itms-apps://apps.apple.com/app/id6761374913")!
        case .doubao: return URL(string: "itms-apps://apps.apple.com/app/id6459478672")!
        }
    }
}

enum AIAppLauncher {
    static func open(_ app: AIApp) {
        open(schemes: app.schemes, fallback: app.storeURL)
    }

    static func openURLString(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return }
        if url.scheme == "http" || url.scheme == "https" {
            UIApplication.shared.open(url)
        } else {
            open(schemes: [trimmed], fallback: nil)
        }
    }

    private static func open(schemes: [String], fallback: URL?) {
        guard let scheme = schemes.first, let url = URL(string: scheme) else {
            if let fallback { UIApplication.shared.open(fallback) }
            return
        }
        UIApplication.shared.open(url, options: [:]) { success in
            if !success {
                if schemes.count > 1 {
                    open(schemes: Array(schemes.dropFirst()), fallback: fallback)
                } else if let fallback {
                    UIApplication.shared.open(fallback)
                }
            }
        }
    }
}
