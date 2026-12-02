import Foundation
import ActivityKit

// Shared between the app and the widget extension. Keep it dependency-free.

struct CountdownAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var subtitle: String
        var target: Date
    }

    var kind: String
}

/// The last-known next deadline. Written by the app, read by widgets through
/// the app group. Falls back to standard defaults so unsigned simulator builds
/// still work (they just cannot share with the widget).
struct CountdownSnapshot: Codable, Equatable {
    var title: String
    var subtitle: String
    var target: Date
    var accent: String
}

enum WidgetSnapshotStore {
    static let appGroup = "group.com.cnzhou.lumen"
    private static let key = "lumen.widget.snapshot"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static func write(_ snapshot: CountdownSnapshot?) {
        if let snapshot, let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    static func read() -> CountdownSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(CountdownSnapshot.self, from: data)
    }
}

// MARK: - Rich widget feed

struct WidgetFeedItem: Codable, Hashable, Identifiable {
    var id: String
    var kind: String          // assignment / exam / notice
    var title: String
    var subtitle: String
    var target: Date?
    var accent: String
}

struct WidgetToken: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var balance: Double
    var currency: String
}

struct WidgetFeed: Codable, Equatable {
    var items: [WidgetFeedItem]
    var tokens: [WidgetToken]
}

enum WidgetFeedStore {
    static let appGroup = "group.com.cnzhou.lumen"
    private static let key = "lumen.widget.feed"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static func read() -> WidgetFeed {
        guard let data = defaults.data(forKey: key),
              let feed = try? JSONDecoder().decode(WidgetFeed.self, from: data) else {
            return WidgetFeed(items: [], tokens: [])
        }
        return feed
    }

    static func write(_ feed: WidgetFeed) {
        if let data = try? JSONEncoder().encode(feed) {
            defaults.set(data, forKey: key)
        }
    }

    static func writeItems(_ items: [WidgetFeedItem]) {
        var feed = read()
        feed.items = items
        write(feed)
    }

    static func writeTokens(_ tokens: [WidgetToken]) {
        var feed = read()
        feed.tokens = tokens
        write(feed)
    }
}

