import Foundation

public struct BookTime: Equatable, Sendable {
    public var bookID: String
    public var seconds: Int

    public init(bookID: String, seconds: Int) {
        self.bookID = bookID
        self.seconds = seconds
    }
}

public struct StatsSummary: Equatable, Sendable {
    public var todaySeconds = 0
    public var weekSeconds = 0
    public var monthSeconds = 0
    public var totalSeconds = 0
    public var sessionCount = 0
    public var readingDays = 0
    public var currentStreak = 0
    public var longestStreak = 0
    public var dailySeconds: [Date: Int] = [:]
    public var books: [BookTime] = []

    public init() {}
}

public struct CalendarDay: Equatable, Identifiable, Sendable {
    public var date: Date
    public var seconds: Int
    public var serverOnly: Bool
    public var isToday: Bool
    public var inMonth: Bool

    public var id: Date { date }
    public var intensity: Int { ReadingStats.intensity(seconds: seconds, serverOnly: serverOnly) }
}

public enum ReadingStats {
    public static func summary(
        sessions: [ReadingSession],
        now: Date,
        calendar: Calendar,
        extraReadingDays: Set<Date> = []
    ) -> StatsSummary {
        var summary = StatsSummary()
        var perBook = [String: Int]()
        for session in sessions {
            let day = calendar.startOfDay(for: session.startedAt)
            summary.dailySeconds[day, default: 0] += session.seconds
            summary.totalSeconds += session.seconds
            perBook[session.bookID, default: 0] += session.seconds
        }
        summary.sessionCount = sessions.count
        summary.books = perBook.map { BookTime(bookID: $0.key, seconds: $0.value) }
            .sorted { $0.seconds == $1.seconds ? $0.bookID < $1.bookID : $0.seconds > $1.seconds }

        let today = calendar.startOfDay(for: now)
        summary.todaySeconds = summary.dailySeconds[today] ?? 0
        if let weekStart = calendar.date(byAdding: .day, value: -6, to: today) {
            summary.weekSeconds = summary.dailySeconds.filter { $0.key >= weekStart && $0.key <= today }.values.reduce(0, +)
        }
        let monthComponents = calendar.dateComponents([.year, .month], from: today)
        summary.monthSeconds = summary.dailySeconds.filter {
            calendar.dateComponents([.year, .month], from: $0.key) == monthComponents
        }.values.reduce(0, +)

        let days = Set(summary.dailySeconds.keys).union(extraReadingDays.map { calendar.startOfDay(for: $0) })
        summary.readingDays = days.count
        let streaks = streaks(days: days, today: today, calendar: calendar)
        summary.currentStreak = streaks.current
        summary.longestStreak = streaks.longest
        return summary
    }

    public static func streaks(days: Set<Date>, today: Date, calendar: Calendar) -> (current: Int, longest: Int) {
        guard !days.isEmpty else { return (0, 0) }
        let ordered = days.sorted()
        var longest = 1
        var run = 1
        for index in 1..<max(ordered.count, 1) where index < ordered.count {
            if let next = calendar.date(byAdding: .day, value: 1, to: ordered[index - 1]), next == ordered[index] {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
        }
        var cursor = today
        if !days.contains(cursor), let yesterday = calendar.date(byAdding: .day, value: -1, to: today) {
            cursor = yesterday
        }
        var current = 0
        while days.contains(cursor) {
            current += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return (current, longest)
    }

    public static func intensity(seconds: Int, serverOnly: Bool) -> Int {
        if seconds <= 0 { return serverOnly ? 1 : 0 }
        let minutes = seconds / 60
        if minutes < 10 { return 1 }
        if minutes < 30 { return 2 }
        if minutes < 60 { return 3 }
        return 4
    }

    public static func monthGrid(
        month: Date,
        dailySeconds: [Date: Int],
        extraDays: Set<Date>,
        now: Date,
        calendar: Calendar
    ) -> [[CalendarDay]] {
        var calendar = calendar
        calendar.firstWeekday = 2
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let monthStart = interval.start
        let weekday = calendar.component(.weekday, from: monthStart)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -lead, to: monthStart) else { return [] }
        let today = calendar.startOfDay(for: now)
        let extra = Set(extraDays.map { calendar.startOfDay(for: $0) })
        let monthComponents = calendar.dateComponents([.year, .month], from: monthStart)
        var weeks = [[CalendarDay]]()
        var cursor = gridStart
        for _ in 0..<6 {
            var week = [CalendarDay]()
            for _ in 0..<7 {
                let seconds = dailySeconds[cursor] ?? 0
                week.append(
                    CalendarDay(
                        date: cursor,
                        seconds: seconds,
                        serverOnly: seconds == 0 && extra.contains(cursor),
                        isToday: cursor == today,
                        inMonth: calendar.dateComponents([.year, .month], from: cursor) == monthComponents
                    )
                )
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            weeks.append(week)
            if !week.contains(where: { $0.inMonth }) { weeks.removeLast(); break }
        }
        return weeks
    }

    public static func durationText(seconds: Int) -> String {
        let minutes = seconds / 60
        if minutes < 1 { return seconds > 0 ? "<1 min" : "0 min" }
        return ReadingTime.text(minutes: minutes)
    }
}

public struct StatsOverview: Equatable, Sendable {
    public var anchorDay: Int
    public var days: Int
    public var history: [UInt8]
    public var readingDays: Int
    public var currentStreak: Int
    public var longestStreak: Int
    public var booksFinished: Int
    public var finishedThisYear: Int
    public var pagesRead: Int
    public var seconds: Int
    public var sessions: Int
    public var todaySeconds: Int
    public var weekSeconds: Int

    public static func decode(_ data: Data) -> StatsOverview? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func int(_ key: String) -> Int {
            if let value = object[key] as? Int { return value }
            if let value = object[key] as? Double { return Int(value) }
            return 0
        }
        guard object["anchor_day"] != nil else { return nil }
        let bytes = (object["history_b64"] as? String).flatMap { Data(base64Encoded: $0) }.map { [UInt8]($0) } ?? []
        return StatsOverview(
            anchorDay: int("anchor_day"),
            days: int("days"),
            history: bytes,
            readingDays: int("reading_days"),
            currentStreak: int("current_streak"),
            longestStreak: int("longest_streak"),
            booksFinished: int("books_finished"),
            finishedThisYear: int("finished_this_year"),
            pagesRead: int("pages_read"),
            seconds: int("seconds"),
            sessions: int("sessions"),
            todaySeconds: int("today_seconds"),
            weekSeconds: int("week_seconds")
        )
    }

    public func readingDates(calendar: Calendar) -> Set<Date> {
        guard let base = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)) else { return [] }
        var result = Set<Date>()
        for offset in 0..<min(days, history.count * 8) {
            let byte = history[offset / 8]
            guard (byte >> UInt8(offset % 8)) & 1 == 1 else { continue }
            if let date = calendar.date(byAdding: .day, value: anchorDay - offset, to: base) {
                result.insert(calendar.startOfDay(for: date))
            }
        }
        return result
    }
}

public struct ServerDayBook: Equatable, Sendable {
    public var document: String
    public var pages: Int
    public var from: Double
    public var to: Double
}

public struct ServerDay: Equatable, Sendable {
    public var day: String
    public var pages: Int
    public var syncs: Int
    public var books: [ServerDayBook]
}

public struct ServerActivity: Equatable, Sendable {
    public var days: [String: ServerDay]
    public var finished: Set<String>

    public static func decode(_ data: Data) -> ServerActivity? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func int(_ value: Any?) -> Int {
            if let value = value as? Int { return value }
            if let value = value as? Double { return Int(value) }
            return 0
        }
        func double(_ value: Any?) -> Double {
            if let value = value as? Double { return value }
            if let value = value as? Int { return Double(value) }
            return 0
        }
        var days = [String: ServerDay]()
        for row in (object["days"] as? [[String: Any]]) ?? [] {
            guard let key = row["day"] as? String else { continue }
            let books: [ServerDayBook] = ((row["books"] as? [[String: Any]]) ?? []).compactMap { book in
                guard let document = book["document"] as? String else { return nil }
                return ServerDayBook(document: document, pages: int(book["pages"]), from: double(book["from"]), to: double(book["to"]))
            }
            days[key] = ServerDay(day: key, pages: int(row["pages"]), syncs: int(row["syncs"]), books: books)
        }
        var finished = Set<String>()
        for book in (object["books"] as? [[String: Any]]) ?? [] {
            if let document = book["document"] as? String, book["finished_at"] != nil, !(book["finished_at"] is NSNull) {
                finished.insert(document)
            }
        }
        return ServerActivity(days: days, finished: finished)
    }
}

extension ReadingStats {
    public static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func sessions(on day: Date, from all: [ReadingSession], calendar: Calendar) -> [ReadingSession] {
        let start = calendar.startOfDay(for: day)
        return all.filter { calendar.startOfDay(for: $0.startedAt) == start }.sorted { $0.startedAt < $1.startedAt }
    }
}
