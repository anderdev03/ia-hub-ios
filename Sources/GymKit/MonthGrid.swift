import FinanceKit

public struct MonthCell: Identifiable, Equatable, Sendable {
    public let day: Day
    public let inMonth: Bool
    public let isToday: Bool
    public let sessionCount: Int

    public var id: String { day.key }
}

public enum MonthGrid {
    public static let weekdayLabels = ["L", "M", "X", "J", "V", "S", "D"]
    public static let monthNames = [
        "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio",
        "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre",
    ]

    public static func title(for month: Day) -> String {
        "\(monthNames[month.month - 1]) \(month.year)"
    }

    public static func weeks(month: Day, today: Day, sessions: [CalendarSession]) -> [[MonthCell]] {
        let first = month.firstOfMonth()
        let start = first.adding(days: -first.weekdayMondayFirst)
        let dim = Day.daysInMonth(year: first.year, month: first.month)
        let lastOfMonth = first.adding(days: dim - 1)
        let rows = ((lastOfMonth.ordinal - start.ordinal) / 7) + 1

        var counts: [String: Int] = [:]
        for s in sessions { counts[String(s.day.prefix(10)), default: 0] += 1 }

        return (0..<rows).map { row in
            (0..<7).map { col in
                let d = start.adding(days: row * 7 + col)
                return MonthCell(
                    day: d,
                    inMonth: d.month == first.month && d.year == first.year,
                    isToday: d == today,
                    sessionCount: counts[d.key] ?? 0
                )
            }
        }
    }
}
