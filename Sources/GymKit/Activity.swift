import Foundation
import FinanceKit

public struct GymActivityDay: Codable, Identifiable, Equatable, Sendable {
    public let day: String
    public let sessions: Int
    public let sets: Int
    public let volumeKg: Double
    public let level: Int

    public var id: String { day }

    public init(day: String, sessions: Int, sets: Int, volumeKg: Double, level: Int) {
        self.day = day
        self.sessions = sessions
        self.sets = sets
        self.volumeKg = volumeKg
        self.level = level
    }
}

public struct GymActivityYear: Codable, Equatable, Sendable {
    public let year: Int
    public let activityFrom: String
    public let activityTo: String
    public let activity: [GymActivityDay]

    public init(year: Int, activityFrom: String, activityTo: String, activity: [GymActivityDay]) {
        self.year = year
        self.activityFrom = activityFrom
        self.activityTo = activityTo
        self.activity = activity
    }
}

public struct ActivityCell: Identifiable, Equatable, Sendable {
    public let day: Day
    public let level: Int
    public let sessions: Int
    public let sets: Int
    public let volumeKg: Double
    public let isToday: Bool

    public var id: String { day.key }
    public var hasActivity: Bool { sessions > 0 }
}

public struct ActivityGrid: Equatable, Sendable {
    public static let rollingWeeks = 53
    public static let rowLabels = ["L", "", "X", "", "V", "", "D"]
    public static let levelOpacity: [Double] = [0, 0.30, 0.52, 0.76, 1.0]
    public static let weekdayShort = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]

    public let year: Int
    public let isCurrent: Bool
    public let weeks: [[ActivityCell?]]
    public let monthLabels: [String]
    public let total: Int

    public var weekCount: Int { weeks.count }

    public var summary: String {
        let noun = total == 1 ? "entrenamiento" : "entrenamientos"
        return "\(total) \(noun) \(isCurrent ? "en el último año" : "en \(year)")"
    }

    public static func monday(of day: Day) -> Day {
        day.adding(days: -day.weekdayMondayFirst)
    }

    public static func years(today: Day, activityYears: [Int]) -> [Int] {
        Array(Set([today.year] + activityYears)).sorted(by: >)
    }

    public static func build(year: Int, today: Day, activity: [GymActivityDay], minLabelGap: Int = 3) -> ActivityGrid {
        let isCurrent = year == today.year
        let rangeStart = isCurrent ? monday(of: today).adding(days: -7 * (rollingWeeks - 1)) : Day(year: year, month: 1, day: 1)
        let rangeEnd = isCurrent ? today : Day(year: year, month: 12, day: 31)
        let from = monday(of: rangeStart)
        let weekCount = isCurrent ? rollingWeeks : max(1, Int((Double(rangeEnd.ordinal - from.ordinal + 1) / 7).rounded(.up)))

        var byDay: [String: GymActivityDay] = [:]
        var total = 0
        for item in activity {
            guard let d = Day(key: String(item.day.prefix(10))), d >= rangeStart, d <= rangeEnd else { continue }
            byDay[d.key] = item
            total += item.sessions
        }

        let weeks: [[ActivityCell?]] = (0..<weekCount).map { w in
            (0..<7).map { d in
                let day = from.adding(days: 7 * w + d)
                guard day >= rangeStart, day <= rangeEnd, day <= today else { return nil }
                let item = byDay[day.key]
                return ActivityCell(
                    day: day,
                    level: item?.level ?? 0,
                    sessions: item?.sessions ?? 0,
                    sets: item?.sets ?? 0,
                    volumeKg: item?.volumeKg ?? 0,
                    isToday: day == today
                )
            }
        }

        let starts = (0..<weekCount).map { from.adding(days: 7 * $0) }
        let months = starts.map { max($0, rangeStart).month }
        var candidates: [Int] = []
        for w in 0..<weekCount {
            if w == 0 {
                if weekCount > 1, months[1] != months[0] { continue }
                candidates.append(0)
            } else if months[w] != months[w - 1] {
                candidates.append(w)
            }
        }
        var kept: [Int] = []
        for w in candidates.reversed() {
            if let next = kept.last, next - w < minLabelGap { continue }
            kept.append(w)
        }
        let keptSet = Set(kept)
        let labels = (0..<weekCount).map { keptSet.contains($0) ? Day.shortMonthNames[months[$0] - 1] : "" }

        return ActivityGrid(year: year, isCurrent: isCurrent, weeks: weeks, monthLabels: labels, total: total)
    }

    public static func cellIndex(x: Double, y: Double, cell: Double, gap: Double, weeks: Int) -> (week: Int, weekday: Int)? {
        guard x >= 0, y >= 0, cell > 0 else { return nil }
        let step = cell + gap
        let w = Int(x / step)
        let d = Int(y / step)
        guard w < weeks, d < 7 else { return nil }
        guard x - Double(w) * step <= cell, y - Double(d) * step <= cell else { return nil }
        return (w, d)
    }

    public static func dayLabel(_ day: Day) -> String {
        "\(weekdayShort[day.weekdayMondayFirst]), \(day.day) \(Day.shortMonthNames[day.month - 1])"
    }

    public static func fullLabel(_ day: Day) -> String {
        "\(day.day) de \(Day.monthNames[day.month - 1].lowercased()) de \(day.year)"
    }

    public static func detail(_ cell: ActivityCell) -> String {
        let head = dayLabel(cell.day)
        guard cell.hasActivity else { return "\(head) · sin entrenamiento" }
        let sessions = cell.sessions == 1 ? "1 sesión" : "\(cell.sessions) sesiones"
        return "\(head) · \(sessions) · \(cell.sets) series · \(GymText.thousands(Int(cell.volumeKg.rounded()))) kg"
    }

    public static func accessibilityLabel(_ cell: ActivityCell) -> String {
        let name = fullLabel(cell.day)
        guard cell.hasActivity else { return "\(name): sin entrenamiento" }
        return "\(name): \(cell.sessions) \(cell.sessions == 1 ? "sesión" : "sesiones"), \(cell.sets) series"
    }

    public static func streakLabel(_ streak: Int) -> String {
        streak > 0 ? "\(streak) \(streak == 1 ? "semana" : "semanas") de racha" : "Sin racha"
    }
}
