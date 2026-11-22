import Foundation
import FinanceKit

public enum GymRange: String, CaseIterable, Identifiable, Sendable {
    case week = "semana"
    case twoWeeks = "2s"
    case month = "mes"
    case threeMonths = "3m"
    case year = "anual"
    case all = "todo"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .week: return "Semana"
        case .twoWeeks: return "2 semanas"
        case .month: return "Mes"
        case .threeMonths: return "3 meses"
        case .year: return "Año"
        case .all: return "Todo"
        }
    }

    public var unit: String {
        switch self {
        case .week: return "esta semana"
        case .twoWeeks: return "últimas 2 semanas"
        case .month: return "último mes"
        case .threeMonths: return "últimos 3 meses"
        case .year: return "último año"
        case .all: return "en total"
        }
    }

    public func from(today: Day) -> Day? {
        switch self {
        case .week: return today.adding(days: -today.weekdayMondayFirst)
        case .twoWeeks: return today.adding(days: -13)
        case .month: return today.adding(days: -29)
        case .threeMonths: return today.adding(days: -89)
        case .year: return today.adding(days: -364)
        case .all: return nil
        }
    }
}

public struct GymSession: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let day: String
    public let routineName: String?
    public let exerciseCount: Int
    public let doneSets: Int
    public let totalSets: Int
    public let volume: Double
    public let durationSeconds: Int?

    public init(id: String, day: String, routineName: String?, exerciseCount: Int, doneSets: Int, totalSets: Int, volume: Double, durationSeconds: Int?) {
        self.id = id
        self.day = day
        self.routineName = routineName
        self.exerciseCount = exerciseCount
        self.doneSets = doneSets
        self.totalSets = totalSets
        self.volume = volume
        self.durationSeconds = durationSeconds
    }

    public static func inRange(_ sessions: [GymSession], range: GymRange, today: Day) -> [GymSession] {
        guard let from = range.from(today: today) else { return sessions }
        return sessions.filter { (Day(key: $0.day) ?? today) >= from }
    }
}

public enum TrendDirection: String, Codable, Sendable {
    case up
    case down
    case flat
}

public enum ProgressSection: String, CaseIterable, Identifiable, Sendable {
    case routines = "rutinas"
    case muscles = "musculos"
    case exercises = "ejercicios"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .routines: return "Rutinas"
        case .muscles: return "Músculos"
        case .exercises: return "Ejercicios"
        }
    }
}

public enum ProgressTab: String, CaseIterable, Identifiable, Sendable {
    case routines = "rutinas"
    case muscles = "musculos"
    case exercises = "ejercicios"
    case strength = "fuerza"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .routines: return "Rutinas"
        case .muscles: return "Músculos"
        case .exercises: return "Ejercicios"
        case .strength: return "Fuerza"
        }
    }

    public var section: ProgressSection? {
        switch self {
        case .routines: return .routines
        case .muscles: return .muscles
        case .exercises: return .exercises
        case .strength: return nil
        }
    }
}

public struct ProgressRow: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let value: String
    public let hint: String
    public let trend: TrendDirection?

    public init(id: String, title: String, subtitle: String, value: String, hint: String, trend: TrendDirection?) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.hint = hint
        self.trend = trend
    }
}

public struct ProgressData: Equatable, Sendable {
    public let routines: [ProgressRow]
    public let muscles: [ProgressRow]
    public let exercises: [ProgressRow]

    public init(routines: [ProgressRow], muscles: [ProgressRow], exercises: [ProgressRow]) {
        self.routines = routines
        self.muscles = muscles
        self.exercises = exercises
    }

    public func rows(_ view: ProgressSection) -> [ProgressRow] {
        switch view {
        case .routines: return routines
        case .muscles: return muscles
        case .exercises: return exercises
        }
    }
}

public struct SessionStats: Equatable, Sendable {
    public let sessions: Int
    public let minutes: Int
    public let volume: Int

    public init(_ list: [GymSession]) {
        sessions = list.count
        minutes = list.reduce(0) { $0 + ($1.durationSeconds ?? 0) / 60 }
        volume = Int(list.reduce(0) { $0 + $1.volume }.rounded())
    }
}

public struct CatalogExercise: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let equipment: String
    public let primaryMuscle: String
    public let level: String
    public let kind: String
    public let imageUrls: [String]
    public let primaryMuscles: [String]

    public init(id: String, name: String, category: String, equipment: String, primaryMuscle: String, level: String, kind: String, imageUrls: [String] = [], primaryMuscles: [String] = []) {
        self.id = id
        self.name = name
        self.category = category
        self.equipment = equipment
        self.primaryMuscle = primaryMuscle
        self.level = level
        self.kind = kind
        self.imageUrls = imageUrls
        self.primaryMuscles = primaryMuscles
    }
}

public struct CatalogGroup: Identifiable, Equatable, Sendable {
    public let category: String
    public let items: [CatalogExercise]
    public var id: String { category }
}

public enum CatalogFilter {
    public static let categories = ["pecho", "espalda", "hombros", "bíceps", "tríceps", "piernas", "antebrazo", "core"]

    public static func label(_ category: String) -> String {
        category.prefix(1).uppercased() + category.dropFirst()
    }

    public static func normalize(_ value: String) -> String {
        value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
    }

    public static func apply(_ items: [CatalogExercise], query: String, category: String?) -> [CatalogExercise] {
        let q = normalize(query.trimmingCharacters(in: .whitespaces))
        return items.filter { item in
            if let category, item.category != category { return false }
            if q.isEmpty { return true }
            return normalize([item.name, item.primaryMuscle, item.equipment].joined(separator: " ")).contains(q)
        }
    }

    public static func groups(_ items: [CatalogExercise]) -> [CatalogGroup] {
        let known = categories.map { c in CatalogGroup(category: c, items: items.filter { $0.category == c }) }
        var extra: [String] = []
        for item in items where !categories.contains(item.category) && !extra.contains(item.category) { extra.append(item.category) }
        let others = extra.map { c in CatalogGroup(category: c, items: items.filter { $0.category == c }) }
        return (known + others).filter { !$0.items.isEmpty }
    }
}

public enum GymFormat {
    public static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        if h > 0 { return "\(h) h \(m) min" }
        return "\(max(m, 1)) min"
    }
}

public struct DetailSet: Identifiable, Equatable, Sendable {
    public let number: Int
    public let weightKg: Double
    public let reps: Int
    public let completed: Bool
    public let isRecord: Bool

    public var id: Int { number }

    public init(number: Int, weightKg: Double, reps: Int, completed: Bool, isRecord: Bool) {
        self.number = number
        self.weightKg = weightKg
        self.reps = reps
        self.completed = completed
        self.isRecord = isRecord
    }
}

public struct DetailExercise: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let equipment: String
    public let sets: [DetailSet]

    public var doneCount: Int { sets.filter(\.completed).count }

    public init(id: String, name: String, category: String, equipment: String, sets: [DetailSet]) {
        self.id = id
        self.name = name
        self.category = category
        self.equipment = equipment
        self.sets = sets
    }
}

public struct SessionDetail: Identifiable, Equatable, Sendable {
    public let id: String
    public let day: String
    public let time: String
    public let routineName: String?
    public let durationSeconds: Int?
    public let exercises: [DetailExercise]

    public var volume: Int {
        Int(exercises.reduce(0.0) { total, ex in
            total + ex.sets.filter(\.completed).reduce(0.0) { $0 + $1.weightKg * Double($1.reps) }
        }.rounded())
    }

    public init(id: String, day: String, time: String, routineName: String?, durationSeconds: Int?, exercises: [DetailExercise]) {
        self.id = id
        self.day = day
        self.time = time
        self.routineName = routineName
        self.durationSeconds = durationSeconds
        self.exercises = exercises
    }
}

public enum WeekStrip {
    public static let weeksBack = 52
    public static let weeksForward = 8

    public static func monday(of day: Day) -> Day {
        day.adding(days: -day.weekdayMondayFirst)
    }

    public static func start(index: Int, today: Day) -> Day {
        monday(of: today).adding(days: index * 7)
    }

    public static func index(of day: Day, today: Day) -> Int {
        let diff = monday(of: day).ordinal - monday(of: today).ordinal
        return diff / 7
    }

    public static func title(index: Int, today: Day) -> String {
        switch index {
        case 0: return "Esta semana"
        case -1: return "Semana pasada"
        case 1: return "Próxima semana"
        default:
            let a = start(index: index, today: today)
            let b = a.adding(days: 6)
            return "\(a.day) \(Day.shortMonthNames[a.month - 1]) – \(b.day) \(Day.shortMonthNames[b.month - 1])"
        }
    }
}

public struct ProgressPoint: Identifiable, Equatable, Sendable {
    public let day: String
    public let value: Double

    public var id: String { day }

    public init(day: String, value: Double) {
        self.day = day
        self.value = value
    }
}

public struct ProgressDetail: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let unit: String
    public let metric: String
    public let points: [ProgressPoint]
    public let stats: [StatText]

    public init(title: String, subtitle: String, unit: String, metric: String, points: [ProgressPoint], stats: [StatText] = []) {
        self.title = title
        self.subtitle = subtitle
        self.unit = unit
        self.metric = metric
        self.points = points
        self.stats = stats
    }

    public var best: ProgressPoint? { points.max { $0.value < $1.value } }
    public var last: ProgressPoint? { points.last }

    public var changePercent: Int? {
        guard let first = points.first, let last = points.last, points.count > 1, first.value > 0 else { return nil }
        return Int(((last.value - first.value) / first.value * 100).rounded())
    }

    public var trend: TrendDirection? {
        guard let change = changePercent else { return nil }
        return change > 2 ? .up : (change < -2 ? .down : .flat)
    }
}
