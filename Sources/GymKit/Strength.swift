import Foundation
import FinanceKit

public struct StrengthOption: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let equipment: String
    public let imageUrls: [String]
    public let primaryMuscles: [String]
    public let sessions: Int

    public init(id: String, name: String, category: String, equipment: String, imageUrls: [String] = [], primaryMuscles: [String] = [], sessions: Int) {
        self.id = id
        self.name = name
        self.category = category
        self.equipment = equipment
        self.imageUrls = imageUrls
        self.primaryMuscles = primaryMuscles
        self.sessions = sessions
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, category, equipment, imageUrls, primaryMuscles, sessions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(String.self, forKey: .category)
        equipment = try c.decode(String.self, forKey: .equipment)
        imageUrls = try c.decodeIfPresent([String].self, forKey: .imageUrls) ?? []
        primaryMuscles = try c.decodeIfPresent([String].self, forKey: .primaryMuscles) ?? []
        sessions = try c.decode(Int.self, forKey: .sessions)
    }

    public var subtitle: String { "\(CatalogFilter.label(category)) · \(equipment)" }
}

public struct StrengthExerciseRef: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let equipment: String

    public init(id: String, name: String, category: String, equipment: String) {
        self.id = id
        self.name = name
        self.category = category
        self.equipment = equipment
    }

    public var subtitle: String { "\(CatalogFilter.label(category)) · \(equipment)" }
}

public struct StrengthPoint: Codable, Identifiable, Equatable, Sendable {
    public let date: String
    public let e1rm: Double
    public let weight: Double
    public let reps: Int

    public var id: String { date }

    public init(date: String, e1rm: Double, weight: Double, reps: Int) {
        self.date = date
        self.e1rm = e1rm
        self.weight = weight
        self.reps = reps
    }
}

public struct RepRecord: Codable, Identifiable, Equatable, Sendable {
    public let range: String
    public let label: String
    public let weight: Double
    public let reps: Int
    public let date: String

    public var id: String { range }

    public init(range: String, label: String, weight: Double, reps: Int, date: String) {
        self.range = range
        self.label = label
        self.weight = weight
        self.reps = reps
        self.date = date
    }
}

public struct StrengthData: Codable, Equatable, Sendable {
    public let exercises: [StrengthOption]
    public let exerciseId: String?
    public let exercise: StrengthExerciseRef?
    public let curve: [StrengthPoint]
    public let records: [RepRecord]
    public let bestE1rm: Double

    public init(exercises: [StrengthOption], exerciseId: String?, exercise: StrengthExerciseRef?, curve: [StrengthPoint], records: [RepRecord], bestE1rm: Double) {
        self.exercises = exercises
        self.exerciseId = exerciseId
        self.exercise = exercise
        self.curve = curve
        self.records = records
        self.bestE1rm = bestE1rm
    }

    private enum CodingKeys: String, CodingKey {
        case exercises, exerciseId, exercise, curve, records, bestE1rm, bestE1Rm
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exercises = try c.decode([StrengthOption].self, forKey: .exercises)
        exerciseId = try c.decodeIfPresent(String.self, forKey: .exerciseId)
        exercise = try c.decodeIfPresent(StrengthExerciseRef.self, forKey: .exercise)
        curve = try c.decode([StrengthPoint].self, forKey: .curve)
        records = try c.decode([RepRecord].self, forKey: .records)
        bestE1rm = try c.decodeIfPresent(Double.self, forKey: .bestE1rm) ?? c.decodeIfPresent(Double.self, forKey: .bestE1Rm) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(exercises, forKey: .exercises)
        try c.encodeIfPresent(exerciseId, forKey: .exerciseId)
        try c.encodeIfPresent(exercise, forKey: .exercise)
        try c.encode(curve, forKey: .curve)
        try c.encode(records, forKey: .records)
        try c.encode(bestE1rm, forKey: .bestE1rm)
    }

    public static let empty = StrengthData(exercises: [], exerciseId: nil, exercise: nil, curve: [], records: [], bestE1rm: 0)

    public var curveMessage: String? {
        switch curve.count {
        case 0: return "No hay datos en este rango."
        case 1: return "Hace falta al menos otra sesión en este rango para ver la curva."
        default: return nil
        }
    }

    public var bestNote: String? {
        bestE1rm > 0 ? "Mejor 1RM estimado: \(GymText.kgES(bestE1rm)) kg · fórmula de Epley con la mejor serie de cada sesión (hasta 12 reps)" : nil
    }

    public static let noWeightedSets = "Todavía no hay series con peso. Completa series con peso en un entrenamiento y aparecerán aquí."
    public static let noRecords = "No hay récords en este rango."
}

public struct MuscleVolumeItem: Codable, Identifiable, Equatable, Sendable {
    public let muscle: String
    public let label: String
    public let category: String
    public let sets: Int
    public let volumeKg: Double
    public let percent: Double

    public var id: String { muscle }

    public init(muscle: String, label: String, category: String, sets: Int, volumeKg: Double, percent: Double) {
        self.muscle = muscle
        self.label = label
        self.category = category
        self.sets = sets
        self.volumeKg = volumeKg
        self.percent = percent
    }

    public var summary: String {
        "\(sets) series · \(MuscleFormat.int(volumeKg)) kg · \(MuscleFormat.percent(percent)) %"
    }
}

public struct MuscleVolumeData: Codable, Equatable, Sendable {
    public let muscles: [MuscleVolumeItem]
    public let totalSets: Int
    public let totalVolumeKg: Double

    public init(muscles: [MuscleVolumeItem], totalSets: Int, totalVolumeKg: Double) {
        self.muscles = muscles
        self.totalSets = totalSets
        self.totalVolumeKg = totalVolumeKg
    }

    public static let empty = MuscleVolumeData(muscles: [], totalSets: 0, totalVolumeKg: 0)

    public var topSets: Int { muscles.map(\.sets).max() ?? 0 }

    public func barFraction(_ item: MuscleVolumeItem) -> Double {
        let top = max(topSets, 1)
        return max(0.02, Double(item.sets) / Double(top))
    }
}

public enum MuscleFormat {
    public static func int(_ value: Double) -> String {
        let digits = String(Int(value.rounded()))
        var out = ""
        for (offset, ch) in digits.reversed().enumerated() {
            if offset > 0, offset % 3 == 0, ch != "-" { out.append(".") }
            out.append(ch)
        }
        return String(out.reversed())
    }

    public static func percent(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        let text = rounded.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(rounded)) : String(format: "%.1f", rounded)
        return text.replacingOccurrences(of: ".", with: ",")
    }
}

extension GymText {
    public static func kgES(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded.truncatingRemainder(dividingBy: 1) == 0 { return String(Int(rounded)) }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text.replacingOccurrences(of: ".", with: ",")
    }

    public static func setLabel(weight: Double, reps: Int) -> String {
        "\(kgES(weight)) kg × \(reps)"
    }
}

public struct StrengthAxis: Equatable, Sendable {
    public let min: Int
    public let max: Int
    public let ticks: [Int]
    public let withYear: Bool

    public static let steps = 4

    public static func make(dates: [String]) -> StrengthAxis? {
        let days = dates.compactMap { Day(key: String($0.prefix(10)))?.ordinal }
        guard let first = days.min(), let last = days.max() else { return nil }
        let startYear = Day(ordinal: first).year
        let endYear = Day(ordinal: last).year
        let withYear = startYear != endYear || last - first > 365
        let ticks: [Int]
        if first == last {
            ticks = [first]
        } else {
            ticks = (0...steps).map { first + Int((Double(last - first) * Double($0) / Double(steps)).rounded()) }
        }
        return StrengthAxis(min: first, max: last, ticks: ticks, withYear: withYear)
    }

    public func time(_ date: String) -> Int? {
        Day(key: String(date.prefix(10)))?.ordinal
    }

    public func label(_ ordinal: Int) -> String {
        let day = Day(ordinal: ordinal)
        let base = "\(day.day) \(Day.shortMonthNames[day.month - 1])"
        guard withYear else { return base }
        return "\(base) \(String(format: "%02d", day.year % 100))"
    }

    public static func longLabel(_ date: String) -> String {
        guard let day = Day(key: String(date.prefix(10))) else { return date }
        return "\(day.day) de \(Day.monthNames[day.month - 1].lowercased()) de \(day.year)"
    }

    public static func recordDate(_ date: String) -> String {
        guard let day = Day(key: String(date.prefix(10))) else { return date }
        return String(format: "%02d/%02d/%04d", day.day, day.month, day.year)
    }
}

public enum ExerciseSort: String, CaseIterable, Sendable {
    case sessions
    case name

    public var label: String {
        switch self {
        case .sessions: return "Más entrenados"
        case .name: return "A–Z"
        }
    }

    public var toggled: ExerciseSort { self == .sessions ? .name : .sessions }
}

public struct ExerciseChip: Identifiable, Equatable, Sendable {
    public let value: String?
    public let label: String
    public let count: Int

    public var id: String { value ?? "all" }
}

public enum ExercisePicker {
    public static func normalize(_ value: String) -> String {
        CatalogFilter.normalize(value)
    }

    private static func nameOrder(_ a: StrengthOption, _ b: StrengthOption) -> Bool {
        a.name.compare(b.name, options: [], range: nil, locale: Locale(identifier: "es_ES")) == .orderedAscending
    }

    public static func sorted(_ items: [StrengthOption], by sort: ExerciseSort) -> [StrengthOption] {
        items.sorted { a, b in
            switch sort {
            case .name: return nameOrder(a, b)
            case .sessions: return a.sessions != b.sessions ? a.sessions > b.sessions : nameOrder(a, b)
            }
        }
    }

    public static func apply(_ items: [StrengthOption], query: String, category: String?, sort: ExerciseSort) -> [StrengthOption] {
        let q = normalize(query.trimmingCharacters(in: .whitespaces))
        let kept = items.filter { item in
            if let category, item.category != category { return false }
            if q.isEmpty { return true }
            return normalize("\(item.name) \(CatalogFilter.label(item.category)) \(item.equipment)").contains(q)
        }
        return sorted(kept, by: sort)
    }

    public static func chips(_ items: [StrengthOption]) -> [ExerciseChip] {
        var counts: [String: Int] = [:]
        for item in items { counts[item.category, default: 0] += 1 }
        var order = CatalogFilter.categories.filter { counts[$0] != nil }
        for item in items where !order.contains(item.category) { order.append(item.category) }
        return [ExerciseChip(value: nil, label: "Todas", count: items.count)]
            + order.map { ExerciseChip(value: $0, label: CatalogFilter.label($0), count: counts[$0] ?? 0) }
    }

    public static func caption(total: Int, shown: Int, filtering: Bool) -> String {
        filtering ? "\(shown) de \(total) ejercicios" : "\(total) ejercicios con series con peso"
    }

    public static func emptyMessage(query: String) -> String {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? "Ningún ejercicio coincide." : "Ningún ejercicio coincide con “\(q)”."
    }
}

public struct StatText: Identifiable, Equatable, Sendable {
    public let label: String?
    public let value: String
    public let suffix: String?
    public let symbol: String?

    public var id: String { "\(label ?? "")\(value)" }

    public init(label: String? = nil, value: String, suffix: String? = nil, symbol: String? = nil) {
        self.label = label
        self.value = value
        self.suffix = suffix
        self.symbol = symbol
    }
}

public enum StatLineText {
    public static func minutes(_ total: Int) -> String {
        let hours = total / 60
        return hours > 0 ? "\(hours) h \(total % 60) min" : "\(total) min"
    }

    public static func summary(_ stats: SessionStats) -> [StatText] {
        [
            StatText(value: String(stats.sessions), suffix: stats.sessions == 1 ? "sesión" : "sesiones", symbol: "figure.strengthtraining.traditional"),
            StatText(value: minutes(stats.minutes), symbol: "clock"),
            StatText(value: GymText.thousands(stats.volume), suffix: "kg", symbol: "scalemass"),
        ]
    }

    public static func session(_ detail: SessionDetail) -> [StatText] {
        [
            StatText(value: dateLabel(detail.day), symbol: "calendar"),
            StatText(value: detail.time, symbol: "clock"),
            StatText(value: detail.durationSeconds.map(GymFormat.duration) ?? "—", symbol: "timer"),
            StatText(value: "\(GymText.thousands(detail.volume)) kg", symbol: "scalemass"),
        ]
    }

    public static func dateLabel(_ key: String) -> String {
        guard let day = Day(key: String(key.prefix(10))) else { return key }
        return String(format: "%02d/%02d/%04d", day.day, day.month, day.year)
    }

    public static func exercise(weighted: Bool, bestWeight: Double, bestReps: Int, bestE1rm: Double, sessions: Int) -> [StatText] {
        weighted
            ? [
                StatText(label: "Mejor serie", value: GymText.setLabel(weight: bestWeight, reps: bestReps)),
                StatText(label: "1RM est.", value: "\(GymText.kgES((bestE1rm * 10).rounded() / 10)) kg"),
            ]
            : [
                StatText(label: "Más reps", value: String(bestReps)),
                StatText(label: "Sesiones", value: String(sessions)),
            ]
    }

    public static func routine(volumes: [Double]) -> [StatText] {
        let best = volumes.max() ?? 0
        let average = volumes.isEmpty ? 0 : (volumes.reduce(0, +) / Double(volumes.count)).rounded()
        return [
            StatText(label: "Mejor sesión", value: "\(GymText.thousands(Int(best.rounded()))) kg"),
            StatText(label: "Volumen medio", value: "\(GymText.thousands(Int(average))) kg"),
        ]
    }
}
