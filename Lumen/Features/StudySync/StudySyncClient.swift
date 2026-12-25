import Foundation

final class StudySyncClient {
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 30
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func health(pairing: StudySyncPairing) async throws -> StudySyncHealthResponse {
        let data = try await request(
            path: "/health",
            method: "GET",
            pairing: pairing,
            requiresAuth: false,
            body: nil,
            timeout: 4
        )
        let response: StudySyncHealthResponse = try decode(StudySyncHealthResponse.self, from: data)
        guard response.ok else {
            throw StudySyncFailure(kind: .server, message: StudySyncMessages.healthNotReady)
        }
        guard response.protocolVersion == StudySyncProtocol.version else {
            throw StudySyncFailure(kind: .protocolMismatch, message: StudySyncMessages.protocolMismatch)
        }
        return response
    }

    func status(pairing: StudySyncPairing) async throws -> StudySyncStatusData {
        let data = try await request(
            path: "/v2/status",
            method: "GET",
            pairing: pairing,
            requiresAuth: true,
            body: nil,
            timeout: 8
        )
        let response: StudySyncStatusResponse = try decode(StudySyncStatusResponse.self, from: data)
        if !response.ok {
            throw failure(from: response.error, fallback: StudySyncMessages.invalidResponse)
        }
        guard response.protocolVersion == StudySyncProtocol.version else {
            throw StudySyncFailure(kind: .protocolMismatch, message: StudySyncMessages.protocolMismatch)
        }
        guard let status = response.data else {
            throw StudySyncFailure(kind: .invalidResponse, message: StudySyncMessages.invalidResponse)
        }
        return status
    }

    func sync(pairing: StudySyncPairing, payload: StudySyncPayload) async throws -> StudySyncSyncData {
        try Task.checkCancellation()

        let body: Data
        do {
            body = try JSONEncoder().encode(payload)
        } catch {
            throw StudySyncFailure(kind: .server, message: "无法生成同步数据。")
        }
        guard body.count <= StudySyncProtocol.maxPayloadBytes else {
            throw StudySyncFailure(kind: .payloadTooLarge, message: StudySyncMessages.payloadTooLarge)
        }

        let data = try await request(
            path: "/v2/sync",
            method: "POST",
            pairing: pairing,
            requiresAuth: true,
            body: body,
            timeout: 20
        )
        let response: StudySyncSyncResponse = try decode(StudySyncSyncResponse.self, from: data)
        if !response.ok {
            throw failure(from: response.error, fallback: StudySyncMessages.invalidResponse)
        }
        guard response.protocolVersion == StudySyncProtocol.version else {
            throw StudySyncFailure(kind: .protocolMismatch, message: StudySyncMessages.protocolMismatch)
        }
        guard let result = response.data else {
            throw StudySyncFailure(kind: .invalidResponse, message: StudySyncMessages.invalidResponse)
        }
        return result
    }

    // MARK: Requests

    private func request(
        path: String,
        method: String,
        pairing: StudySyncPairing,
        requiresAuth: Bool,
        body: Data?,
        timeout: TimeInterval
    ) async throws -> Data {
        try Task.checkCancellation()

        var components = URLComponents()
        components.scheme = "http"
        components.host = pairing.host
        components.port = pairing.port
        components.path = path
        guard let url = components.url else {
            throw StudySyncFailure(kind: .invalidResponse, message: "电脑端地址无效。")
        }

        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: timeout
        )
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if requiresAuth {
            request.setValue("Bearer \(pairing.token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        #if DEBUG
        print("[StudySync] \(method) \(url.absoluteString)")
        #endif

        let data: Data
        let response: URLResponse
        do {
            let result = try await session.data(for: request)
            data = result.0
            response = result.1
        } catch is CancellationError {
            throw StudySyncFailure(kind: .cancelled, message: "")
        } catch let error as URLError {
            if error.code == .cancelled {
                throw StudySyncFailure(kind: .cancelled, message: "")
            }
            #if DEBUG
            print("[StudySync] network error \(error.code.rawValue): \(error.localizedDescription)")
            #endif
            throw StudySyncFailure(kind: .network, message: StudySyncMessages.network)
        } catch {
            if Task.isCancelled {
                throw StudySyncFailure(kind: .cancelled, message: "")
            }
            throw StudySyncFailure(kind: .network, message: StudySyncMessages.network)
        }

        guard let http = response as? HTTPURLResponse else {
            throw StudySyncFailure(kind: .invalidResponse, message: StudySyncMessages.invalidResponse)
        }

        #if DEBUG
        print("[StudySync] HTTP \(http.statusCode), \(data.count) bytes")
        #endif

        guard (200..<300).contains(http.statusCode) else {
            let envelope = try? JSONDecoder().decode(StudySyncErrorEnvelope.self, from: data)
            let code = envelope?.error?.code
            let message = envelope?.error?.message?.trimmingCharacters(in: .whitespacesAndNewlines)

            if http.statusCode == 401 || code == "unauthorized" {
                throw StudySyncFailure(kind: .unauthorized, message: StudySyncMessages.unauthorized)
            }
            if code == "unsupported-protocol" {
                throw StudySyncFailure(kind: .protocolMismatch, message: StudySyncMessages.protocolMismatch)
            }
            if http.statusCode == 413 || code == "payload-too-large" {
                throw StudySyncFailure(kind: .payloadTooLarge, message: StudySyncMessages.payloadTooLarge)
            }
            if let message, !message.isEmpty {
                throw StudySyncFailure(kind: .server, message: "电脑端返回错误：\(message)")
            }
            throw StudySyncFailure(
                kind: .server,
                message: "电脑端返回错误（HTTP \(http.statusCode)）。"
            )
        }
        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            #if DEBUG
            print("[StudySync] decode failed: \(error)")
            #endif
            throw StudySyncFailure(kind: .decoding, message: StudySyncMessages.decoding)
        }
    }

    private func failure(from error: StudySyncErrorBody?, fallback: String) -> StudySyncFailure {
        if let code = error?.code {
            if code == "unauthorized" {
                return StudySyncFailure(kind: .unauthorized, message: StudySyncMessages.unauthorized)
            }
            if code == "unsupported-protocol" {
                return StudySyncFailure(kind: .protocolMismatch, message: StudySyncMessages.protocolMismatch)
            }
            if code == "payload-too-large" {
                return StudySyncFailure(kind: .payloadTooLarge, message: StudySyncMessages.payloadTooLarge)
            }
        }
        let message = error?.message?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message, !message.isEmpty {
            return StudySyncFailure(kind: .server, message: "电脑端返回错误：\(message)")
        }
        return StudySyncFailure(kind: .server, message: fallback)
    }
}
