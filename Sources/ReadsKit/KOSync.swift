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

public struct DeviceProgress: Equatable, Sendable {
    public var deviceID: String
    public var device: String
    public var percentage: Double
    public var progress: String
    public var timestamp: Date?

    public init(deviceID: String, device: String, percentage: Double, progress: String, timestamp: Date?) {
        self.deviceID = deviceID
        self.device = device
        self.percentage = percentage
        self.progress = progress
        self.timestamp = timestamp
    }
}

public struct RemoteDocument: Equatable, Sendable {
    public var document: String
    public var title: String?
    public var author: String?
    public var filename: String?
    public var percentage: Double
    public var device: String
    public var timestamp: Date?
    public var status: String?
    public var statusAt: Date?

    public init(document: String, title: String?, author: String?, filename: String?, percentage: Double, device: String, timestamp: Date?, status: String? = nil, statusAt: Date? = nil) {
        self.status = status
        self.statusAt = statusAt
        self.document = document
        self.title = title
        self.author = author
        self.filename = filename
        self.percentage = percentage
        self.device = device
        self.timestamp = timestamp
    }
}

public enum BookMatcher {
    public static func normalize(_ text: String?) -> String {
        guard let text else { return "" }
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }

    public static func candidates(title: String, author: String, fileName: String, in documents: [RemoteDocument]) -> [RemoteDocument] {
        let wantedTitle = normalize(title)
        let wantedAuthor = normalize(author)
        let wantedFile = normalize(((fileName as NSString).lastPathComponent as NSString).deletingPathExtension)
        var scored = [(score: Int, document: RemoteDocument)]()
        for document in documents {
            var score = 0
            let remoteFile = normalize((document.filename.map { ($0 as NSString).deletingPathExtension }) ?? "")
            let remoteTitle = normalize(document.title)
            let remoteAuthor = normalize(document.author)
            if !wantedFile.isEmpty, wantedFile == remoteFile { score += 4 }
            if !wantedTitle.isEmpty, !remoteTitle.isEmpty {
                if wantedTitle == remoteTitle { score += 3 }
                else if wantedTitle.contains(remoteTitle) || remoteTitle.contains(wantedTitle) { score += 2 }
            }
            if score > 0, !wantedAuthor.isEmpty, !remoteAuthor.isEmpty,
               wantedAuthor.contains(remoteAuthor) || remoteAuthor.contains(wantedAuthor) { score += 1 }
            if score >= 2 { scored.append((score, document)) }
        }
        return scored.sorted { $0.score == $1.score ? ($0.document.timestamp ?? .distantPast) > ($1.document.timestamp ?? .distantPast) : $0.score > $1.score }.map(\.document)
    }
}

extension BookMatcher {
    public static func unmatched(documents: [RemoteDocument], books: [Book], knownIDs: Set<String>) -> [RemoteDocument] {
        var matched = knownIDs
        for book in books {
            if let best = candidates(title: book.title, author: book.author, fileName: book.fileName, in: documents).first {
                matched.insert(best.document)
            }
        }
        var seen = Set<String>()
        var result = [RemoteDocument]()
        for document in documents where !matched.contains(document.document) {
            let name = normalize(document.title).isEmpty
                ? normalize((document.filename.map { ($0 as NSString).deletingPathExtension }) ?? "")
                : normalize(document.title)
            guard !name.isEmpty else { continue }
            let key = name + "|" + normalize(document.author)
            if seen.insert(key).inserted { result.append(document) }
        }
        return result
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

    public func fetchDevices(document: String) async throws -> [DeviceProgress] {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        let (data, status) = try await perform(path: "/api/v1/progress/\(encoded)")
        switch status {
        case 200: return KOSyncClient.decodeDevices(data)
        case 404: return []
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public struct BookmarkPage: Equatable, Sendable {
        public var items: [RemoteBookmark]
        public var until: Int
        public var more: Bool
    }

    public func fetchBookmarks(document: String, since: Int, limit: Int = 100) async throws -> BookmarkPage {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        let (data, status) = try await perform(path: "/api/v1/bookmarks/\(encoded)?since=\(since)&limit=\(min(max(limit, 1), 100))")
        switch status {
        case 200: return KOSyncClient.decodeBookmarks(data, since: since)
        case 404: return BookmarkPage(items: [], until: since, more: false)
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func pushBookmarks(document: String, items: [Bookmark]) async throws {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        var index = 0
        while index < items.count {
            let batch = Array(items[index..<min(index + 50, items.count)])
            index += 50
            let payload: [[String: Any]] = batch.map { bookmark in
                if bookmark.deleted { return ["id": bookmark.id, "deleted": 1] }
                var row: [String: Any] = [
                    "id": bookmark.id,
                    "xpath": bookmark.xpath,
                    "percentage": (min(max(bookmark.percentage, 0), 1) * 10000).rounded() / 10000,
                    "summary": String(bookmark.summary.prefix(160)),
                ]
                if !bookmark.name.isEmpty { row["name"] = bookmark.name }
                return row
            }
            guard let body = try? JSONSerialization.data(withJSONObject: ["items": payload]) else { throw KOSyncError.invalidResponse }
            let (_, status) = try await perform(path: "/api/v1/bookmarks/\(encoded)", method: "PUT", body: body)
            switch status {
            case 200, 202: continue
            case 401: throw KOSyncError.unauthorized
            default: throw KOSyncError.server(status)
            }
        }
    }

    public static func decodeBookmarks(_ data: Data, since: Int) -> BookmarkPage {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return BookmarkPage(items: [], until: since, more: false)
        }
        let rows = (object["items"] as? [[String: Any]]) ?? []
        let items: [RemoteBookmark] = rows.compactMap { row in
            guard let id = row["id"] as? String, let xpath = row["xpath"] as? String else { return nil }
            return RemoteBookmark(
                id: id,
                xpath: xpath,
                percentage: number(row["percentage"]) ?? 0,
                summary: row["summary"] as? String ?? "",
                name: row["name"] as? String ?? "",
                deleted: (number(row["deleted"]) ?? 0) != 0
            )
        }
        let until = number(object["until"]).map { Int($0) } ?? since
        return BookmarkPage(items: items, until: until, more: (object["more"] as? Bool) ?? false)
    }

    public func pushSessions(deviceID: String, sessions: [ReadingSession]) async throws -> Set<String> {
        var accepted = Set<String>()
        var index = 0
        while index < sessions.count {
            let batch = Array(sessions[index..<min(index + 20, sessions.count)])
            index += 20
            let items: [[String: Any]] = batch.map { session in
                [
                    "session_id": session.id,
                    "document": session.document,
                    "started_at": Int(session.startedAt.timeIntervalSince1970),
                    "ended_at": Int(session.endedAt.timeIntervalSince1970),
                    "seconds": session.seconds,
                    "utc_offset_minutes": session.utcOffsetMinutes,
                ]
            }
            guard let body = try? JSONSerialization.data(withJSONObject: ["device_id": deviceID, "items": items]) else {
                throw KOSyncError.invalidResponse
            }
            let (data, status) = try await perform(path: "/api/v1/stats/sessions", method: "PUT", body: body)
            switch status {
            case 200, 202:
                let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                let ids = (object?["accepted_session_ids"] as? [String]) ?? []
                accepted.formUnion(ids)
                if let refused = object?["refused"] as? [Any], !refused.isEmpty {
                    accepted.formUnion(batch.map(\.id))
                }
            case 401: throw KOSyncError.unauthorized
            default: throw KOSyncError.server(status)
            }
        }
        return accepted
    }

    public func fetchStatsOverview(timeZone: TimeZone = .current, days: Int = 365) async throws -> StatsOverview? {
        let offset = -(timeZone.secondsFromGMT() / 60)
        let (data, status) = try await perform(path: "/api/v1/stats/overview?tz=\(offset)&days=\(min(max(days, 1), 3650))")
        switch status {
        case 200: return StatsOverview.decode(data)
        case 404: return nil
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public struct HighlightPage: Equatable, Sendable {
        public var items: [RemoteHighlight]
        public var until: Int
        public var more: Bool
    }

    public func fetchHighlights(document: String, since: Int, limit: Int = 100) async throws -> HighlightPage {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        let (data, status) = try await perform(path: "/api/v1/clippings/\(encoded)?since=\(since)&limit=\(min(max(limit, 1), 100))")
        switch status {
        case 200: return KOSyncClient.decodeHighlights(data, since: since)
        case 404: return HighlightPage(items: [], until: since, more: false)
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func pushHighlights(document: String, items: [Highlight]) async throws {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        var index = 0
        while index < items.count {
            let batch = Array(items[index..<min(index + 50, items.count)])
            index += 50
            let payload: [[String: Any]] = batch.map { highlight in
                if highlight.deleted { return ["id": highlight.id, "deleted": 1] }
                return [
                    "id": highlight.id,
                    "spine": max(highlight.spine, 0),
                    "chapter": String(highlight.chapter.prefix(64)),
                    "text": highlight.text,
                    "note": highlight.note,
                    "color": highlight.color.rawValue,
                    "created_at": Int(highlight.createdAt.timeIntervalSince1970),
                ]
            }
            guard let body = try? JSONSerialization.data(withJSONObject: ["items": payload]) else { throw KOSyncError.invalidResponse }
            let (_, status) = try await perform(path: "/api/v1/clippings/\(encoded)", method: "PUT", body: body)
            switch status {
            case 200, 202: continue
            case 401: throw KOSyncError.unauthorized
            default: throw KOSyncError.server(status)
            }
        }
    }

    public static func decodeHighlights(_ data: Data, since: Int) -> HighlightPage {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return HighlightPage(items: [], until: since, more: false)
        }
        let rows = (object["items"] as? [[String: Any]]) ?? []
        let items: [RemoteHighlight] = rows.compactMap { row in
            guard let id = row["id"] as? String else { return nil }
            return RemoteHighlight(
                id: id,
                spine: number(row["spine"]).map { Int($0) } ?? 0,
                chapter: row["chapter"] as? String ?? "",
                text: row["text"] as? String ?? "",
                note: row["note"] as? String ?? "",
                color: row["color"] as? String,
                createdAt: number(row["created_at"]).map { Date(timeIntervalSince1970: $0) } ?? Date(),
                deleted: (number(row["deleted"]) ?? 0) != 0
            )
        }
        let until = number(object["until"]).map { Int($0) } ?? since
        return HighlightPage(items: items, until: until, more: (object["more"] as? Bool) ?? false)
    }

    public func fetchActivity(timeZone: TimeZone = .current) async throws -> ServerActivity? {
        let offset = -(timeZone.secondsFromGMT() / 60)
        let (data, status) = try await perform(path: "/api/v1/stats/activity?tz=\(offset)")
        switch status {
        case 200: return ServerActivity.decode(data)
        case 404: return nil
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func fetchSessionLog(timeZone: TimeZone = .current) async throws -> [ReadingSession] {
        let offset = -(timeZone.secondsFromGMT() / 60)
        let (data, status) = try await perform(path: "/api/v1/stats/sessions/export?tz=\(offset)")
        switch status {
        case 200: return SessionLog.parse(data)
        case 404: return []
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func setStatus(document: String, finished: Bool?) async throws {
        let encoded = document.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? document
        let payload: [String: Any] = ["status": finished.map { $0 ? "finished" : "reading" } ?? NSNull()]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { throw KOSyncError.invalidResponse }
        let (_, status) = try await perform(path: "/api/v1/documents/\(encoded)/status", method: "PUT", body: body)
        switch status {
        case 200, 202, 204: return
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func listDocuments(limit: Int = 200) async throws -> [RemoteDocument] {
        let (data, status) = try await perform(path: "/api/v1/progress?limit=\(min(max(limit, 1), 500))")
        switch status {
        case 200: return KOSyncClient.decodeDocuments(data)
        case 401: throw KOSyncError.unauthorized
        default: throw KOSyncError.server(status)
        }
    }

    public func listLibrary(maxPages: Int = 4) async throws -> [RemoteDocument] {
        var all = [RemoteDocument]()
        var cursor: String?
        for _ in 0..<maxPages {
            var path = "/api/v1/documents"
            if let cursor, let encoded = cursor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                path += "?cursor=\(encoded)"
            }
            let (data, status) = try await perform(path: path)
            switch status {
            case 200: break
            case 401: throw KOSyncError.unauthorized
            default: throw KOSyncError.server(status)
            }
            all.append(contentsOf: KOSyncClient.decodeDocuments(data))
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let next = object["next"] as? String, !next.isEmpty else { break }
            cursor = next
        }
        return all
    }

    public static func decodeDevices(_ data: Data) -> [DeviceProgress] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = object["devices"] as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let percentage = number(row["percentage"]) else { return nil }
            return DeviceProgress(
                deviceID: row["device_id"] as? String ?? "",
                device: row["device"] as? String ?? "",
                percentage: min(max(percentage, 0), 1),
                progress: row["progress"] as? String ?? "",
                timestamp: number(row["timestamp"]).map { Date(timeIntervalSince1970: $0) }
            )
        }
    }

    public static func decodeDocuments(_ data: Data) -> [RemoteDocument] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = object["items"] as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let document = row["document"] as? String, !document.isEmpty else { return nil }
            return RemoteDocument(
                document: document,
                title: row["title"] as? String,
                author: row["author"] as? String,
                filename: row["filename"] as? String,
                percentage: number(row["percentage"]) ?? 0,
                device: row["device"] as? String ?? "",
                timestamp: number(row["timestamp"]).map { Date(timeIntervalSince1970: $0) },
                status: row["status"] as? String,
                statusAt: number(row["status_at"]).map { Date(timeIntervalSince1970: $0) }
            )
        }
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let text = value as? String { return Double(text) }
        return nil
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
