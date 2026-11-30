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
