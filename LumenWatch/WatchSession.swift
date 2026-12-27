import Foundation
import WatchConnectivity
import WatchKit
import WidgetKit

@MainActor
final class WatchSession: NSObject, ObservableObject {
    static let shared = WatchSession()

    @Published private(set) var snapshot: WatchDailySnapshot = WatchSnapshotStore.read() ?? .empty
    @Published private(set) var isReachable = false
    @Published private(set) var lastSyncAt: Date? = WatchSnapshotStore.lastSyncDate()
    @Published private(set) var lastError: String?
    @Published private(set) var isSyncing = false

    private var started = false

    var hasData: Bool {
        snapshot.generatedAt != .distantPast
    }

    func start() {
        if ProcessInfo.processInfo.arguments.contains("-WatchPreviewSeed")
            || ProcessInfo.processInfo.environment["WATCH_PREVIEW_SEED"] == "1" {
            apply(WatchPreviewSeed.snapshot())
        }

        guard !started else {
            requestSnapshot()
            return
        }
        started = true

        guard WCSession.isSupported() else {
            lastError = "无法连接 iPhone"
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func requestSnapshot() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        isReachable = session.isReachable
        guard session.activationState == .activated else { return }

        isSyncing = true
        let payload: [String: Any] = [WatchSyncKeys.request: WatchSyncKeys.requestSnapshot]
        if session.isReachable {
            session.sendMessage(payload, replyHandler: { [weak self] reply in
                Task { @MainActor in
                    self?.isSyncing = false
                    self?.ingest(reply)
                }
            }, errorHandler: { [weak self] error in
                Task { @MainActor in
                    self?.isSyncing = false
                    self?.lastError = error.localizedDescription
                    session.transferUserInfo(payload)
                }
            })
        } else {
            session.transferUserInfo(payload)
            isSyncing = false
        }
        flushPending()
    }

    func setAssignmentDone(id: String, done: Bool) {
        var next = snapshot
        if let index = next.assignments.firstIndex(where: { $0.id == id }) {
            next.assignments[index].done = done
            next.assignments[index].updatedAt = .now
            apply(next)
        }
        send(.setAssignmentDone(id: id, done: done, updatedAt: .now))
    }

    func setExamDone(id: String, done: Bool) {
        var next = snapshot
        if let index = next.exams.firstIndex(where: { $0.id == id }) {
            next.exams[index].done = done
            next.exams[index].updatedAt = .now
            apply(next)
        }
        send(.setExamDone(id: id, done: done, updatedAt: .now))
    }

    private func send(_ mutation: WatchMutation) {
        var pending = WatchSnapshotStore.readPending()
        pending.append(mutation)
        WatchSnapshotStore.writePending(pending)
        flushPending()
    }

    private func flushPending() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let pending = WatchSnapshotStore.readPending()
        guard !pending.isEmpty else { return }

        var remaining: [WatchMutation] = []
        for mutation in pending {
            guard let data = try? JSONEncoder().encode(mutation) else { continue }
            let payload: [String: Any] = [WatchSyncKeys.mutation: data]
            if session.isReachable {
                session.sendMessage(payload, replyHandler: { [weak self] reply in
                    Task { @MainActor in
                        self?.ingest(reply)
                    }
                }, errorHandler: { _ in
                    session.transferUserInfo(payload)
                })
            } else {
                session.transferUserInfo(payload)
            }
        }
        WatchSnapshotStore.writePending(remaining)
    }

    private func ingest(_ payload: [String: Any]) {
        if let data = payload[WatchSyncKeys.snapshot] as? Data,
           let snapshot = try? JSONDecoder().decode(WatchDailySnapshot.self, from: data) {
            apply(snapshot)
        }
        if let context = WCSession.default.receivedApplicationContext as [String: Any]?,
           payload[WatchSyncKeys.snapshot] == nil {
            if let data = context[WatchSyncKeys.snapshot] as? Data,
               let snapshot = try? JSONDecoder().decode(WatchDailySnapshot.self, from: data) {
                apply(snapshot)
            }
        }
    }

    private func apply(_ snapshot: WatchDailySnapshot) {
        self.snapshot = snapshot
        lastSyncAt = snapshot.generatedAt
        lastError = nil
        WatchSnapshotStore.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension WatchSession: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.isReachable = session.isReachable
            if let error {
                self.lastError = error.localizedDescription
            }
            if let data = session.receivedApplicationContext[WatchSyncKeys.snapshot] as? Data,
               let snapshot = try? JSONDecoder().decode(WatchDailySnapshot.self, from: data) {
                self.apply(snapshot)
            }
            self.requestSnapshot()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.isReachable = session.isReachable
            if session.isReachable {
                self.requestSnapshot()
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            self.ingest(applicationContext)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            self.ingest(message)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in
            self.ingest(userInfo)
        }
    }
}
