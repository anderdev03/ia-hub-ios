import Foundation

public enum StatsPeriod: String, CaseIterable, Sendable {
    case week, month, year, all

    public var label: String {
        switch self {
        case .week: return "Semana"
        case .month: return "Mes"
        case .year: return "Año"
        case .all: return "Todo"
        }
    }

    public var previousLabel: String {
        switch self {
        case .week: return "la semana anterior"
        case .month: return "el mes anterior"
        case .year: return "el año anterior"
        case .all: return ""
        }
    }
}

public struct StatsBucket: Equatable, Identifiable, Sendable {
    public var start: Date
    public var end: Date
    public var seconds: Int
    public var books: [BookTime]
    public var id: Date { start }
}

public struct BookShare: Equatable, Identifiable, Sendable {
    public var bookID: String
    public var seconds: Int
    public var fraction: Double
    public var id: String { bookID }
}

public struct PeriodReport: Equatable, Sendable {
    public var start: Date
    public var end: Date
    public var seconds = 0
    /// Tiempo del periodo anterior en el mismo tramo; nil si no hay con qué comparar.
    public var previousSeconds: Int?
    public var readingDays = 0
    public var sessionCount = 0
    public var averageSessionSeconds = 0
    public var longestSessionSeconds = 0
    public var buckets: [StatsBucket] = []
    public var bucketsAreDays = true
    public var books: [BookShare] = []
    /// Segundos por hora del día (0...23).
    public var hourly = [Int](repeating: 0, count: 24)
    /// Segundos por día de la semana, lunes primero.
    public var weekday = [Int](repeating: 0, count: 7)
    public var bestDay: (date: Date, seconds: Int)?

    public var deltaSeconds: Int? { previousSeconds.map { seconds - $0 } }

    public static func == (a: PeriodReport, b: PeriodReport) -> Bool {
        a.start == b.start && a.end == b.end && a.seconds == b.seconds && a.previousSeconds == b.previousSeconds
            && a.readingDays == b.readingDays && a.sessionCount == b.sessionCount && a.buckets == b.buckets
            && a.books == b.books && a.hourly == b.hourly && a.weekday == b.weekday
    }
}

public enum PeriodStats {
    public static func interval(period: StatsPeriod, offset: Int, sessions: [ReadingSession], now: Date, calendar: Calendar) -> (Date, Date) {
        var calendar = calendar
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        switch period {
        case .all:
            let first = sessions.map(\.startedAt).min() ?? now
            let start = calendar.date(from: calendar.dateComponents([.year, .month], from: first)) ?? first
            let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
            return (start, end)
        case .week, .month, .year:
            let component: Calendar.Component = period == .week ? .weekOfYear : (period == .month ? .month : .year)
            let base = calendar.dateInterval(of: component, for: now)
                ?? DateInterval(start: calendar.startOfDay(for: now), duration: 86_400)
            let start = calendar.date(byAdding: component, value: offset, to: base.start) ?? base.start
            let end = calendar.date(byAdding: component, value: 1, to: start) ?? base.end
            return (start, end)
        }
    }

    public static func report(
        sessions: [ReadingSession],
        period: StatsPeriod,
        offset: Int = 0,
        now: Date,
        calendar: Calendar
    ) -> PeriodReport {
        var calendar = calendar
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        let (start, end) = interval(period: period, offset: offset, sessions: sessions, now: now, calendar: calendar)
        var report = PeriodReport(start: start, end: end)
        let inside = sessions.filter { $0.startedAt >= start && $0.startedAt < end }
        report.seconds = inside.reduce(0) { $0 + $1.seconds }
        report.sessionCount = inside.count
        report.longestSessionSeconds = inside.map(\.seconds).max() ?? 0
        report.averageSessionSeconds = inside.isEmpty ? 0 : report.seconds / inside.count

        var days = [Date: Int]()
        var perBook = [String: Int]()
        for session in inside {
            days[calendar.startOfDay(for: session.startedAt), default: 0] += session.seconds
            perBook[session.bookID, default: 0] += session.seconds
            addHours(session, into: &report.hourly, calendar: calendar)
            let index = (calendar.component(.weekday, from: session.startedAt) + 5) % 7
            report.weekday[index] += session.seconds
        }
        report.readingDays = days.count
        if let best = days.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }) {
            report.bestDay = (best.key, best.value)
        }
        report.books = perBook
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .map { BookShare(bookID: $0.key, seconds: $0.value, fraction: report.seconds > 0 ? Double($0.value) / Double(report.seconds) : 0) }
        buildBuckets(&report, inside: inside, period: period, calendar: calendar)

        if period != .all {
            let (prevStart, prevEnd) = interval(period: period, offset: offset - 1, sessions: sessions, now: now, calendar: calendar)
            var limit = prevEnd
            if offset == 0 {
                let elapsed = max(now.timeIntervalSince(start), 0)
                limit = min(prevEnd, prevStart.addingTimeInterval(elapsed))
            }
            report.previousSeconds = sessions
                .filter { $0.startedAt >= prevStart && $0.startedAt < limit }
                .reduce(0) { $0 + $1.seconds }
        }
        return report
    }

    private static func buildBuckets(_ report: inout PeriodReport, inside: [ReadingSession], period: StatsPeriod, calendar: Calendar) {
        let step: Calendar.Component
        switch period {
        case .week, .month:
            step = .day
        case .year:
            step = .month
        case .all:
            let months = calendar.dateComponents([.month], from: report.start, to: report.end).month ?? 0
            step = months > 24 ? .year : .month
        }
        report.bucketsAreDays = step == .day
        var cursor = report.start
        var buckets = [StatsBucket]()
        while cursor < report.end, buckets.count < 400 {
            let next = calendar.date(byAdding: step, value: 1, to: cursor) ?? report.end
            let members = inside.filter { $0.startedAt >= cursor && $0.startedAt < next }
            var perBook = [String: Int]()
            for session in members { perBook[session.bookID, default: 0] += session.seconds }
            buckets.append(StatsBucket(
                start: cursor,
                end: next,
                seconds: members.reduce(0) { $0 + $1.seconds },
                books: perBook.map { BookTime(bookID: $0.key, seconds: $0.value) }
                    .sorted { $0.seconds == $1.seconds ? $0.bookID < $1.bookID : $0.seconds > $1.seconds }
            ))
            cursor = next
        }
        report.buckets = buckets
    }

    /// Reparte los segundos de la sesión entre las horas que abarca, en proporción al tiempo en cada una.
    private static func addHours(_ session: ReadingSession, into hourly: inout [Int], calendar: Calendar) {
        let span = session.endedAt.timeIntervalSince(session.startedAt)
        guard span > 0 else {
            hourly[calendar.component(.hour, from: session.startedAt)] += session.seconds
            return
        }
        var cursor = session.startedAt
        var assigned = 0
        while cursor < session.endedAt {
            let hour = calendar.component(.hour, from: cursor)
            let nextHour = calendar.nextDate(
                after: cursor,
                matching: DateComponents(minute: 0, second: 0),
                matchingPolicy: .nextTime
            ) ?? session.endedAt
            let sliceEnd = min(nextHour, session.endedAt)
            let share = Int((sliceEnd.timeIntervalSince(cursor) / span * Double(session.seconds)).rounded())
            hourly[hour] += share
            assigned += share
            cursor = sliceEnd
        }
        let rest = session.seconds - assigned
        if rest != 0 { hourly[calendar.component(.hour, from: session.startedAt)] += rest }
    }

    /// "mañana", "tarde" o "noche" según dónde se concentra la lectura; nil si no hay datos.
    public static func dominantPartOfDay(hourly: [Int]) -> String? {
        guard hourly.count == 24, hourly.reduce(0, +) > 0 else { return nil }
        let parts: [(String, Range<Int>)] = [("por la mañana", 6..<14), ("por la tarde", 14..<21), ("por la noche", 21..<30)]
        func total(_ range: Range<Int>) -> Int { range.reduce(0) { $0 + hourly[$1 % 24] } }
        return parts.max { total($0.1) < total($1.1) }?.0
    }
}
