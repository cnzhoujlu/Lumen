import Foundation
import SwiftData
import Combine

@MainActor
final class StudySyncStore: ObservableObject {
    static let shared = StudySyncStore()

    private static let pairingKey = "lumen.studybuddy.pairing.v1"

    private let defaults: UserDefaults
    private let client: StudySyncClient
    private let autoSyncInterval: TimeInterval = 30
    private var lastAutoSyncAttempt: Date? = nil

    @Published private(set) var pairing: StudySyncPairing?
    @Published private(set) var isSyncing = false
    @Published private(set) var progressMessage: String? = nil
    @Published private(set) var errorMessage: String?
    @Published private(set) var needsRepair: Bool
    @Published private(set) var serverStatus: StudySyncStatusData? = nil
    @Published private(set) var isCheckingStatus = false

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.client = StudySyncClient()
        let loaded = Self.loadPairing(from: defaults)
        if let loaded, loaded.version != StudySyncProtocol.version {
            defaults.removeObject(forKey: Self.pairingKey)
            _pairing = Published(initialValue: nil)
            _needsRepair = Published(initialValue: false)
            _errorMessage = Published(initialValue: StudySyncMessages.oldPairing)
        } else {
            _pairing = Published(initialValue: loaded)
            _needsRepair = Published(initialValue: loaded?.needsRepair ?? false)
            _errorMessage = Published(initialValue: (loaded?.needsRepair ?? false) ? StudySyncMessages.unauthorized : nil)
        }
    }

    var isPaired: Bool {
        pairing != nil
    }

    // MARK: Pairing

    func pair(rawQR: String, context: ModelContext) async {
        guard !isSyncing, !isCheckingStatus else { return }

        guard let qr = StudySyncQRCode.parse(rawQR) else {
            errorMessage = StudySyncMessages.invalidQR
            return
        }
        guard qr.version == StudySyncProtocol.version else {
            errorMessage = StudySyncMessages.unsupportedVersion
            return
        }

        errorMessage = nil
        isSyncing = true
        progressMessage = "正在连接电脑端…"
        defer {
            isSyncing = false
            progressMessage = nil
        }

        do {
            let candidate = StudySyncPairing(
                host: qr.host,
                port: qr.port,
                token: qr.token,
                version: qr.version
            )
            _ = try await client.health(pairing: candidate)
            try Task.checkCancellation()

            pairing = candidate
            needsRepair = false
            serverStatus = nil
            persistPairing()

            progressMessage = "正在同步学期、课程、考试和作业…"
            lastAutoSyncAttempt = Date()
            let result = try await uploadAndApply(pairing: candidate, context: context)
            try Task.checkCancellation()
            applySuccess(result, basedOn: candidate)
        } catch {
            handle(error)
        }
    }

    func unpair() {
        guard !isSyncing, !isCheckingStatus else { return }
        pairing = nil
        defaults.removeObject(forKey: Self.pairingKey)
        needsRepair = false
        errorMessage = nil
        serverStatus = nil
        lastAutoSyncAttempt = nil
    }

    // MARK: Sync

    func syncNow(context: ModelContext, manual: Bool = true) async {
        guard let current = pairing else {
            if manual { errorMessage = StudySyncMessages.notPaired }
            return
        }
        guard !isSyncing, !isCheckingStatus else { return }
        guard !needsRepair else {
            if manual { errorMessage = StudySyncMessages.unauthorized }
            return
        }

        isSyncing = true
        progressMessage = "正在检查电脑端…"
        errorMessage = nil
        lastAutoSyncAttempt = Date()
        defer {
            isSyncing = false
            progressMessage = nil
        }

        do {
            try Task.checkCancellation()
            _ = try await client.health(pairing: current)
            try Task.checkCancellation()

            progressMessage = "正在同步学期、课程、考试和作业…"
            let result = try await uploadAndApply(pairing: current, context: context)
            try Task.checkCancellation()
            applySuccess(result, basedOn: current)
        } catch {
            handle(error)
        }
    }

    func autoSyncIfNeeded(context: ModelContext) async {
        guard pairing != nil, !needsRepair else { return }
        if let lastAutoSyncAttempt,
           Date().timeIntervalSince(lastAutoSyncAttempt) < autoSyncInterval {
            return
        }
        await syncNow(context: context, manual: false)
    }

    func refreshStatus() async {
        guard let current = pairing, !isSyncing, !isCheckingStatus, !needsRepair else { return }
        isCheckingStatus = true
        defer { isCheckingStatus = false }

        do {
            let data = try await client.status(pairing: current)
            try Task.checkCancellation()
            serverStatus = data
            errorMessage = nil
        } catch {
            handle(error)
        }
    }

    // MARK: Upload, apply, verify

    private func uploadAndApply(
        pairing current: StudySyncPairing,
        context: ModelContext
    ) async throws -> StudySyncSyncData {
        let first = try await client.sync(
            pairing: current,
            payload: StudySyncPayloadBuilder.make(context: context)
        )
        try Task.checkCancellation()

        let firstDiagnostics = try applyAndVerify(first, context: context)
        try Task.checkCancellation()
        if firstDiagnostics.isEmpty {
            return first
        }

        progressMessage = "正在重试双端同步…"
        let retry = try await client.sync(
            pairing: current,
            payload: StudySyncPayloadBuilder.make(context: context)
        )
        try Task.checkCancellation()

        let retryDiagnostics = try applyAndVerify(retry, context: context)
        try Task.checkCancellation()
        if retryDiagnostics.isEmpty {
            return retry
        }

        let detail = retryDiagnostics.joined(separator: "；")
        throw StudySyncFailure(
            kind: .verification,
            message: "双端数据核对未通过：\(detail)"
        )
    }

    private func applyAndVerify(
        _ result: StudySyncSyncData,
        context: ModelContext
    ) throws -> [String] {
        guard let snapshot = result.snapshot else {
            throw StudySyncFailure(
                kind: .invalidResponse,
                message: "电脑端返回的同步结果缺少快照。"
            )
        }
        guard let totals = result.totals else {
            throw StudySyncFailure(
                kind: .invalidResponse,
                message: "电脑端返回的同步结果缺少对账数量。"
            )
        }

        let tombstones = result.tombstones ?? []
        progressMessage = "正在应用电脑端数据…"
        try StudySyncApplier.apply(
            snapshot: snapshot,
            tombstones: tombstones,
            context: context
        )

        progressMessage = "正在核对双端数据…"
        return try StudySyncApplier.verify(
            snapshot: snapshot,
            totals: totals,
            tombstones: tombstones,
            context: context
        )
    }

    // MARK: Results

    private func applySuccess(_ result: StudySyncSyncData, basedOn current: StudySyncPairing) {
        guard let active = pairing,
              active.host == current.host,
              active.port == current.port,
              active.token == current.token else {
            return
        }

        var updated = current
        updated.lastSyncedAt = StudySyncDates.parseISO8601(result.syncedAt) ?? Date()
        updated.lastSummary = result.summary
        updated.lastTotals = result.totals
        updated.lastToPhone = result.toPhone
        updated.lastDeviceName = result.deviceName
        updated.lastStrategy = result.strategy
        updated.lastRevision = result.revision
        updated.needsRepair = false

        pairing = updated
        needsRepair = false
        errorMessage = nil
        persistPairing()
    }

    private func handle(_ error: Error) {
        if let failure = error as? StudySyncFailure {
            if failure.kind == .cancelled { return }
            if failure.kind == .unauthorized {
                markNeedsRepair()
            }
            errorMessage = failure.message
        } else if error is CancellationError {
            return
        } else {
            errorMessage = "同步失败：\(error.localizedDescription)"
        }
    }

    private func markNeedsRepair() {
        needsRepair = true
        if var current = pairing {
            current.needsRepair = true
            pairing = current
            persistPairing()
        }
    }

    // MARK: Persistence

    private func persistPairing() {
        guard let pairing else {
            defaults.removeObject(forKey: Self.pairingKey)
            return
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(pairing) else { return }
        defaults.set(data, forKey: Self.pairingKey)
    }

    private static func loadPairing(from defaults: UserDefaults) -> StudySyncPairing? {
        guard let data = defaults.data(forKey: Self.pairingKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(StudySyncPairing.self, from: data)
    }
}
