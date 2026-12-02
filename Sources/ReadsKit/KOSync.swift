import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct KOSyncCredentials: Codable, Equatable, Sendable {
    public var username: String
    public var key: String

    public init(username: String, key: String) {
        self.username = username
        self.key = key
    }

    public init(username: String, password: String) {
        self.init(username: username, key: DocumentHash.authKey(password: password))
    }
}

public struct RemoteProgress: Equatable, Sendable {
    public var document: String
    public var progress: String
    public var percentage: Double
    public var device: String
    public var deviceID: String
    public var timestamp: Date?

    public init(document: String, progress: String, percentage: Double, device: String, deviceID: String, timestamp: Date? = nil) {
        self.document = document
        self.progress = progress
        self.percentage = percentage
        self.device = device
        self.deviceID = deviceID
        self.timestamp = timestamp
    }
}

public enum KOSyncError: Error, Equatable, Sendable {
    case invalidServer
    case unauthorized
    case server(Int)
    case network
    case invalidResponse
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, Int)
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (Data, Int) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw KOSyncError.invalidResponse }
        return (data, http.statusCode)
    }
}

public struct KOSyncClient: Sendable {
    public static let defaultServer = "https://sync.crosspointreader.com"

    public let baseURL: URL
    public let credentials: KOSyncCredentials
    private let transport: HTTPTransport

    public init(server: String, credentials: KOSyncCredentials, transport: HTTPTransport = URLSessionTransport()) throws {
        guard let url = KOSyncClient.normalize(server) else { throw KOSyncError.invalidServer }
        self.baseURL = url
        self.credentials = credentials
        self.transport = transport
    }

    public static func normalize(_ server: String) -> URL? {
        var text = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let host = url.host, !host.isEmpty else { return nil }
        guard url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }

    public func authorize() async throws {
        let (_, status) = try await perform(path: "/users/auth")
        switch status {
        case 200: return
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func fetchProgress(document: String) async throws -> RemoteProgress? {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        let (data, status) = try await perform(path: "/syncs/progress/\(encoded)")
        switch status {
        case 200: return KOSyncClient.decodeProgress(data)
        case 404: return nil
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public static func decodeProgress(_ data: Data) -> RemoteProgress? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        guard let progress = object["progress"] as? String, !progress.isEmpty else { return nil }
        let percentage: Double
        if let value = object["percentage"] as? Double {
            percentage = value
        } else if let text = object["percentage"] as? String, let value = Double(text) {
            percentage = value
        } else {
            return nil
        }
        var timestamp: Date?
        if let seconds = object["timestamp"] as? Double { timestamp = Date(timeIntervalSince1970: seconds) }
        return RemoteProgress(
            document: object["document"] as? String ?? "",
            progress: progress,
            percentage: min(max(percentage, 0), 1),
            device: object["device"] as? String ?? "",
            deviceID: object["device_id"] as? String ?? "",
            timestamp: timestamp
        )
    }

    public func pushProgress(document: String, progress: String, percentage: Double, device: String, deviceID: String) async throws {
        let rounded = (min(max(percentage, 0), 1) * 10000).rounded() / 10000
        let payload: [String: Any] = [
            "document": document,
            "progress": progress,
            "percentage": rounded,
            "device": device,
            "device_id": deviceID,
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { throw KOSyncError.invalidResponse }
        let (_, status) = try await perform(path: "/syncs/progress", method: "PUT", body: body)
        switch status {
        case 200, 202: return
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    private func perform(path: String, method: String = "GET", body: Data? = nil) async throws -> (Data, Int) {
        guard let url = URL(string: baseURL.absoluteString + path) else { throw KOSyncError.invalidServer }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        request.setValue("application/vnd.koreader.v1+json", forHTTPHeaderField: "Accept")
        request.setValue(credentials.username, forHTTPHeaderField: "x-auth-user")
        request.setValue(credentials.key, forHTTPHeaderField: "x-auth-key")
        do {
            return try await transport.send(request)
        } catch let error as KOSyncError {
            throw error
        } catch {
            throw KOSyncError.network
        }
    }
}

public enum SyncDecision {
    public static let minimumGap = 0.01
    public static let plausibleGap = 0.12

    public static func shouldOfferRemote(remote: RemoteProgress?, localProgress: Double, localDeviceID: String) -> Bool {
        guard let remote, remote.deviceID != localDeviceID else { return false }
        return remote.percentage > localProgress + minimumGap
    }

    public static func isPlausible(estimated: Double, remote: Double) -> Bool {
        abs(estimated - remote) <= plausibleGap
    }
}

public struct PushThrottle: Sendable {
    public static let minimumInterval: TimeInterval = 30
    public static let minimumDelta = 0.0005

    public private(set) var lastPush: Date?
    public private(set) var lastProgress: Double?

    public init() {}

    public func shouldPush(progress: Double, now: Date, force: Bool) -> Bool {
        if force { return lastProgress.map { abs(progress - $0) >= PushThrottle.minimumDelta } ?? true }
        if let lastProgress, abs(progress - lastProgress) < PushThrottle.minimumDelta { return false }
        guard let lastPush else { return true }
        return now.timeIntervalSince(lastPush) >= PushThrottle.minimumInterval
    }

    public mutating func didPush(progress: Double, at date: Date) {
        lastPush = date
        lastProgress = progress
    }
}
