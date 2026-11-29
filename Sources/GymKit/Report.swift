import Foundation
import FinanceKit

public struct GymMonthTotals: Codable, Equatable, Sendable {
    public let sessions: Int
    public let totalSeconds: Int
    public let volumeKg: Double
    public let trainingDays: Int

    public init(sessions: Int, totalSeconds: Int, volumeKg: Double, trainingDays: Int) {
        self.sessions = sessions
        self.totalSeconds = totalSeconds
        self.volumeKg = volumeKg
        self.trainingDays = trainingDays
    }

    public static let zero = GymMonthTotals(sessions: 0, totalSeconds: 0, volumeKg: 0, trainingDays: 0)
}

public struct ReportRecord: Codable, Identifiable, Equatable, Sendable {
    public let exerciseId: String
    public let exerciseName: String
    public let range: String
    public let label: String
    public let weight: Double
    public let reps: Int
    public let e1rm: Double
    public let date: String

    public var id: String { "\(exerciseId):\(range)" }

    public init(exerciseId: String, exerciseName: String, range: String, label: String, weight: Double, reps: Int, e1rm: Double, date: String) {
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.range = range
        self.label = label
        self.weight = weight
        self.reps = reps
        self.e1rm = e1rm
        self.date = date
    }

    public var subtitle: String { "\(label) · \(ReportFormat.shortDate(date))" }
    public var weightText: String { GymText.kgES(weight) }
}

public struct ReportMuscle: Codable, Identifiable, Equatable, Sendable {
    public let muscle: String
    public let label: String
    public let category: String
    public let sets: Int
    public let volumeKg: Double
    public let percent: Double
    public let previousSets: Int

    public var id: String { muscle }

    public init(muscle: String, label: String, category: String, sets: Int, volumeKg: Double, percent: Double, previousSets: Int) {
        self.muscle = muscle
        self.label = label
        self.category = category
        self.sets = sets
        self.volumeKg = volumeKg
        self.percent = percent
        self.previousSets = previousSets
    }

    public var summary: String {
        "\(sets) series · \(MuscleFormat.int(volumeKg)) kg · \(MuscleFormat.percent(percent)) %"
    }

    public func delta(scale: Double?) -> Int? {
        ReportDelta.pct(current: Double(sets), previous: Double(previousSets), scale: scale)
    }
}

public struct GymMonthlyReport: Codable, Equatable, Sendable {
    public let month: String
    public let previousMonth: String
    public let sessions: Int
    public let totalSeconds: Int
    public let volumeKg: Double
    public let trainingDays: Int
    public let previous: GymMonthTotals
    public let records: [ReportRecord]
    public let muscles: [ReportMuscle]
    public let totalSets: Int

    public init(
        month: String,
        previousMonth: String,
        sessions: Int,
        totalSeconds: Int,
        volumeKg: Double,
        trainingDays: Int,
        previous: GymMonthTotals,
        records: [ReportRecord],
        muscles: [ReportMuscle],
        totalSets: Int
    ) {
        self.month = month
        self.previousMonth = previousMonth
        self.sessions = sessions
        self.totalSeconds = totalSeconds
        self.volumeKg = volumeKg
        self.trainingDays = trainingDays
        self.previous = previous
        self.records = records
        self.muscles = muscles
        self.totalSets = totalSets
    }

    public static let recordsPreview = 8
    public static let musclesPreview = 6
    public static let emptyMessage = "Sin entrenamientos este mes."

    public var isEmpty: Bool { sessions == 0 }
    public var topMuscles: [ReportMuscle] { Array(muscles.prefix(Self.musclesPreview)) }
    public var topSets: Int { topMuscles.first?.sets ?? 1 }
    public var hiddenRecords: Int { max(0, records.count - Self.recordsPreview) }

    public func visibleRecords(all: Bool) -> [ReportRecord] {
        all ? records : Array(records.prefix(Self.recordsPreview))
    }

    public func barFraction(_ item: ReportMuscle) -> Double {
        max(0.02, Double(item.sets) / Double(max(topSets, 1)))
    }

    public func deltaScale(today: Day) -> Double? { ReportDelta.scale(month: month, today: today) }

    public func deltaNote(today: Day) -> String? {
        month == today.monthKey && deltaScale(today: today) != nil ? ReportDelta.paceNote : nil
    }

    public func stats(today: Day) -> [ReportStat] {
        let scale = deltaScale(today: today)
        return [
            ReportStat(value: String(sessions), suffix: "ses.", delta: ReportDelta.pct(current: Double(sessions), previous: Double(previous.sessions), scale: scale)),
            ReportStat(value: ReportFormat.hm(totalSeconds), suffix: nil, delta: ReportDelta.pct(current: Double(totalSeconds), previous: Double(previous.totalSeconds), scale: scale)),
            ReportStat(value: MuscleFormat.int(volumeKg), suffix: "kg", delta: ReportDelta.pct(current: volumeKg, previous: previous.volumeKg, scale: scale)),
        ]
    }

    public var daysText: String {
        "\(trainingDays) \(trainingDays == 1 ? "día entrenado" : "días entrenados") · \(previous.trainingDays) el mes anterior"
    }
}

public struct ReportStat: Identifiable, Equatable, Sendable {
    public let value: String
    public let suffix: String?
    public let delta: Int?

    public var id: String { "\(value)\(suffix ?? "")" }
}

public enum ReportDelta {
    public static let minElapsedDays = 7
    public static let paceNote = "% frente al ritmo del mes anterior"

    public static func scale(month: String, today: Day) -> Double? {
        guard month == today.monthKey else { return 1 }
        guard today.day >= minElapsedDays else { return nil }
        return Double(today.day) / Double(Day.daysInMonth(year: today.year, month: today.month))
    }

    public static func pct(current: Double, previous: Double, scale: Double? = 1) -> Int? {
        guard let scale, scale > 0 else { return nil }
        let expected = previous * scale
        guard expected != 0 else { return nil }
        let value = Int(((current - expected) / expected * 100).rounded())
        return value == 0 ? nil : value
    }

    public static func label(_ value: Int) -> String {
        value > 0 ? "+\(value)%" : "\(value)%"
    }
}

public enum ReportFormat {
    public static func hm(_ seconds: Int) -> String {
        let minutes = Int((Double(seconds) / 60).rounded())
        let hours = minutes / 60
        return hours > 0 ? "\(hours) h \(minutes % 60) min" : "\(minutes) min"
    }

    public static func shortDate(_ date: String) -> String {
        guard let day = Day(key: String(date.prefix(10))) else { return date }
        return "\(day.day) \(Day.shortMonthNames[day.month - 1])"
    }
}

public enum ReportMonth {
    public static func current(today: Day) -> String { today.monthKey }

    public static func isValid(_ key: String) -> Bool {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]) else { return false }
        return y >= 0 && (1...12).contains(m)
    }

    public static func shift(_ key: String, by delta: Int) -> String {
        guard isValid(key) else { return key }
        let parts = key.split(separator: "-")
        let total = Int(parts[0])! * 12 + Int(parts[1])! - 1 + delta
        let year = Int((Double(total) / 12).rounded(.down))
        return String(format: "%04d-%02d", year, total - year * 12 + 1)
    }

    public static func canGoForward(_ key: String, today: Day) -> Bool {
        key < current(today: today)
    }

    public static func label(_ key: String) -> String {
        guard isValid(key) else { return key }
        let parts = key.split(separator: "-")
        let name = Day.monthNames[Int(parts[1])! - 1]
        return "\(name.prefix(1).uppercased())\(name.dropFirst()) \(parts[0])"
    }
}
