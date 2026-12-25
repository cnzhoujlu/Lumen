import Foundation

/// Local cache of the daily snapshot. App Groups do not share containers
/// between iPhone and Watch, so each device keeps its own copy under the same
/// identifier. WatchConnectivity is the transport between the two devices.
enum WatchSnapshotStore {
    static let appGroup = "group.com.cnzhou.lumen"
    private static let snapshotKey = "lumen.watch.snapshot"
    private static let pendingKey = "lumen.watch.pendingMutations"
    private static let lastSyncKey = "lumen.watch.lastSync"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static func write(_ snapshot: WatchDailySnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: snapshotKey)
            defaults.set(Date().timeIntervalSince1970, forKey: lastSyncKey)
        }
    }

    static func read() -> WatchDailySnapshot? {
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WatchDailySnapshot.self, from: data)
    }

    static func lastSyncDate() -> Date? {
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
