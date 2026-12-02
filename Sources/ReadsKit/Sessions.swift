import Foundation

public struct ReadingSession: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var bookID: String
    public var document: String
    public var startedAt: Date
    public var endedAt: Date
    public var seconds: Int
    public var utcOffsetMinutes: Int
    public var uploaded: Bool

    public init(
        id: String,
        bookID: String,
        document: String,
        startedAt: Date,
        endedAt: Date,
        seconds: Int,
        utcOffsetMinutes: Int,
        uploaded: Bool = false
    ) {
        self.id = id
        self.bookID = bookID
        self.document = document
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.seconds = seconds
        self.utcOffsetMinutes = utcOffsetMinutes
        self.uploaded = uploaded
    }
}

public struct SessionClock: Sendable {
    public static let idleLimit: TimeInterval = 180
    public static let minimumSeconds = 10

    public private(set) var startedAt: Date
    public private(set) var lastActivity: Date
    public private(set) var activeSeconds: TimeInterval = 0

    public init(start: Date) {
        startedAt = start
        lastActivity = start
    }

    public mutating func activity(at now: Date) {
        let gap = now.timeIntervalSince(lastActivity)
        if gap > 0 { activeSeconds += min(gap, SessionClock.idleLimit) }
        if now > lastActivity { lastActivity = now }
    }

    public func finish(bookID: String, document: String, now: Date, timeZone: TimeZone = .current) -> ReadingSession? {
        var closing = self
        closing.activity(at: now)
        let seconds = Int(closing.activeSeconds.rounded())
        guard seconds >= SessionClock.minimumSeconds else { return nil }
        let span = Int(closing.lastActivity.timeIntervalSince(startedAt))
        return ReadingSession(
            id: SessionClock.makeID(bookID: bookID, start: startedAt),
            bookID: bookID,
            document: document,
            startedAt: startedAt,
            endedAt: closing.lastActivity,
            seconds: min(seconds, max(span, SessionClock.minimumSeconds)),
            utcOffsetMinutes: timeZone.secondsFromGMT(for: startedAt) / 60
        )
    }

    public static func makeID(bookID: String, start: Date) -> String {
        String(SHA256.hex("\(bookID)-\(Int(start.timeIntervalSince1970))").prefix(24))
    }
}

public enum SessionStorage {
    public static let limit = 5000

    public static func load(from url: URL) -> [ReadingSession] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ReadingSession].self, from: data)) ?? []
    }

    public static func save(_ sessions: [ReadingSession], to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let trimmed = Array(sessions.suffix(limit))
        guard let data = try? encoder.encode(trimmed) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
