import Foundation

/// Local cache of the daily snapshot. App Groups do not share containers
/// between iPhone and Watch, so each device keeps its own copy under the same
/// identifier. WatchConnectivity is the transport between the two devices.
/// The Watch app and its complication extension share the Watch copy through
/// a file in that group container. UserDefaults stays as a fallback for the
/// Watch app itself when the group container is unavailable.
enum WatchSnapshotStore {
    static let appGroup = "group.com.cnzhou.lumen"
    private static let snapshotKey = "lumen.watch.snapshot"
    private static let pendingKey = "lumen.watch.pendingMutations"
    private static let lastSyncKey = "lumen.watch.lastSync"
    private static let snapshotFileName = "watch-daily-snapshot.json"
    private static let lastSyncFileName = "watch-daily-last-sync"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    private static var groupDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static func write(_ snapshot: WatchDailySnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
        let syncedAt = Date().timeIntervalSince1970
        defaults.set(syncedAt, forKey: lastSyncKey)
        guard let directory = groupDirectory else { return }
        try? data.write(to: directory.appendingPathComponent(snapshotFileName), options: .atomic)
        try? String(syncedAt).write(
            to: directory.appendingPathComponent(lastSyncFileName),
            atomically: true,
            encoding: .utf8
        )
    }

    static func read() -> WatchDailySnapshot? {
        if let directory = groupDirectory {
            let url = directory.appendingPathComponent(snapshotFileName)
            if let data = try? Data(contentsOf: url),
               let snapshot = try? JSONDecoder().decode(WatchDailySnapshot.self, from: data) {
                return snapshot
            }
        }
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WatchDailySnapshot.self, from: data)
    }

    static func lastSyncDate() -> Date? {
        if let directory = groupDirectory {
            let url = directory.appendingPathComponent(lastSyncFileName)
            if let text = try? String(contentsOf: url, encoding: .utf8),
               let value = Double(text), value > 0 {
                return Date(timeIntervalSince1970: value)
            }
        }
        let value = defaults.double(forKey: lastSyncKey)
        return value > 0 ? Date(timeIntervalSince1970: value) : nil
    }

    static func writePending(_ mutations: [WatchMutation]) {
        if let data = try? JSONEncoder().encode(mutations) {
            defaults.set(data, forKey: pendingKey)
        }
    }

    static func readPending() -> [WatchMutation] {
        guard let data = defaults.data(forKey: pendingKey) else { return [] }
        return (try? JSONDecoder().decode([WatchMutation].self, from: data)) ?? []
    }
}
