import Foundation
import FinanceKit

public struct GymExercise: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let equipment: String
    public let imageUrls: [String]
    public let primaryMuscles: [String]

    public init(id: String, name: String, category: String, equipment: String, imageUrls: [String] = [], primaryMuscles: [String] = []) {
        self.id = id
        self.name = name
        self.category = category
        self.equipment = equipment
        self.imageUrls = imageUrls
        self.primaryMuscles = primaryMuscles
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, category, equipment, imageUrls, primaryMuscles
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(String.self, forKey: .category)
        equipment = try c.decode(String.self, forKey: .equipment)
        imageUrls = try c.decodeIfPresent([String].self, forKey: .imageUrls) ?? []
        primaryMuscles = try c.decodeIfPresent([String].self, forKey: .primaryMuscles) ?? []
    }
}

public struct RoutineExercise: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let exercise: GymExercise
    public var sets: Int
    public var reps: Int
    public var restSeconds: Int
    public let lastWeightKg: Double?

    public init(id: String, exercise: GymExercise, sets: Int, reps: Int, restSeconds: Int, lastWeightKg: Double? = nil) {
        self.id = id
        self.exercise = exercise
        self.sets = sets
        self.reps = reps
        self.restSeconds = restSeconds
        self.lastWeightKg = lastWeightKg
    }
}

public struct Routine: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var weekdays: [Int]
    public var exercises: [RoutineExercise]

    public var exerciseCount: Int { exercises.count }
    public var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    public init(id: String, name: String, weekdays: [Int], exercises: [RoutineExercise]) {
        self.id = id
        self.name = name
        self.weekdays = weekdays
        self.exercises = exercises
    }
}

extension Routine {
    public mutating func toggleWeekday(_ day: Int) {
        if weekdays.contains(day) { weekdays.removeAll { $0 == day } } else { weekdays.append(day); weekdays.sort() }
    }

    public mutating func addExercise(_ exercise: GymExercise, lineId: String) {
        exercises.append(RoutineExercise(id: lineId, exercise: exercise, sets: 3, reps: 10, restSeconds: 90))
    }

    public mutating func removeExercise(lineId: String) {
        exercises.removeAll { $0.id == lineId }
    }

    public mutating func updateLine(lineId: String, sets: Int? = nil, reps: Int? = nil, restSeconds: Int? = nil) {
        guard let i = exercises.firstIndex(where: { $0.id == lineId }) else { return }
        if let sets { exercises[i].sets = min(max(sets, 1), 20) }
        if let reps { exercises[i].reps = min(max(reps, 1), 100) }
        if let restSeconds { exercises[i].restSeconds = min(max(restSeconds, 0), 600) }
    }

    public mutating func moveExercise(from source: Int, to destination: Int) {
        guard exercises.indices.contains(source), exercises.indices.contains(destination), source != destination else { return }
        exercises.insert(exercises.remove(at: source), at: destination)
    }
}

public enum RecurringStatus: String, Codable, Sendable {
    case done
    case skipped
    case pending
}

public struct GymRecurringItem: Codable, Identifiable, Equatable, Sendable {
    public let routineId: String
    public let name: String
    public let weekday: Int
    public let exerciseCount: Int
    public let status: RecurringStatus
    public let doneDay: String?
    public let avgMinutes: Int?
    public let lastDay: String?

    public var id: String { "\(routineId):\(weekday)" }

    public init(
        routineId: String,
        name: String,
        weekday: Int,
        exerciseCount: Int,
        status: RecurringStatus,
        doneDay: String? = nil,
        avgMinutes: Int? = nil,
        lastDay: String? = nil
    ) {
        self.routineId = routineId
        self.name = name
        self.weekday = weekday
        self.exerciseCount = exerciseCount
        self.status = status
        self.doneDay = doneDay
        self.avgMinutes = avgMinutes
        self.lastDay = lastDay
    }
}

public struct CalendarSession: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let day: String
    public let routineName: String?

    public init(id: String, day: String, routineName: String?) {
        self.id = id
        self.day = day
        self.routineName = routineName
    }
}

public struct WeekVolume: Codable, Identifiable, Equatable, Sendable {
    public let start: String
    public let volume: Double

    public var id: String { start }

    public init(start: String, volume: Double) {
        self.start = start
        self.volume = volume
    }
}

public struct RecordItem: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let exercise: String
    public let weightKg: Double
    public let reps: Int
    public let day: String

    public init(id: String, exercise: String, weightKg: Double, reps: Int, day: String) {
        self.id = id
        self.exercise = exercise
        self.weightKg = weightKg
        self.reps = reps
        self.day = day
    }
}

public struct GymHome: Codable, Equatable, Sendable {
    public let calendar: [CalendarSession]
    public let recurring: [GymRecurringItem]
    public let weeklyVolume: [WeekVolume]
    public let streak: Int
    public let records: [RecordItem]
    public let activityFrom: String?
    public let activity: [GymActivityDay]
    public let activityYears: [Int]

    public init(
        calendar: [CalendarSession],
        recurring: [GymRecurringItem],
        weeklyVolume: [WeekVolume],
        streak: Int,
        records: [RecordItem],
        activityFrom: String? = nil,
        activity: [GymActivityDay] = [],
        activityYears: [Int] = []
    ) {
        self.calendar = calendar
        self.recurring = recurring
        self.weeklyVolume = weeklyVolume
        self.streak = streak
        self.records = records
        self.activityFrom = activityFrom
        self.activity = activity
        self.activityYears = activityYears
    }

    private enum CodingKeys: String, CodingKey {
        case calendar, recurring, weeklyVolume, streak, records, activityFrom, activity, activityYears
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        calendar = try c.decode([CalendarSession].self, forKey: .calendar)
        recurring = try c.decode([GymRecurringItem].self, forKey: .recurring)
        weeklyVolume = try c.decode([WeekVolume].self, forKey: .weeklyVolume)
        streak = try c.decode(Int.self, forKey: .streak)
        records = try c.decode([RecordItem].self, forKey: .records)
        activityFrom = try c.decodeIfPresent(String.self, forKey: .activityFrom)
        activity = try c.decodeIfPresent([GymActivityDay].self, forKey: .activity) ?? []
        activityYears = try c.decodeIfPresent([Int].self, forKey: .activityYears) ?? []
    }

    public var recurringDone: Int { recurring.filter { $0.status == .done }.count }
    public var recurringTotal: Int { recurring.filter { $0.status != .skipped }.count }
}

public protocol GymRepository: Sendable {
    func home(today: Day) async throws -> GymHome
    func routines() async throws -> [Routine]
    func setCheck(routineId: String, weekday: Int, status: RecurringStatus?) async throws
    @discardableResult
    func saveRoutine(_ routine: Routine) async throws -> Routine
    func deleteRoutine(id: String) async throws
    func sessions(today: Day) async throws -> [GymSession]
    func sessionDetail(id: String, today: Day) async throws -> SessionDetail?
    func activity(year: Int) async throws -> GymActivityYear
    func progress(range: GymRange, today: Day) async throws -> ProgressData
    func progressDetail(section: ProgressSection, id: String, range: GymRange, today: Day) async throws -> ProgressDetail?
    func strength(exerciseId: String?, range: GymRange, today: Day) async throws -> StrengthData
    func muscleVolume(range: GymRange, today: Day) async throws -> MuscleVolumeData
    func monthlyReport(month: String?) async throws -> GymMonthlyReport
    func catalog() async throws -> [CatalogExercise]
    func startSession(routineId: String?) async throws -> LiveSnapshot
    func liveSnapshot(sessionId: String) async throws -> LiveSnapshot
    func activeSession() async throws -> ActiveSession?
    func saveSet(setId: String, weightKg: Double, reps: Int, completed: Bool) async throws
    func addSet(sessionExerciseId: String) async throws
    func removeSet(setId: String) async throws
    func addSessionExercise(sessionId: String, exerciseId: String) async throws
    func swapSessionExercise(sessionExerciseId: String, exerciseId: String) async throws
    func finishSession(id: String, durationSeconds: Int) async throws
    func discardSession(id: String) async throws
}

public enum DueTone: Sendable {
    case overdue
    case today
    case soon
    case later
}

public struct DueLabel: Equatable, Sendable {
    public let text: String
    public let tone: DueTone

    public static func of(weekday: Int, todayIndex: Int, names: [String]) -> DueLabel {
        let diff = weekday - todayIndex
        if diff < 0 { return DueLabel(text: "Sin hacer", tone: .overdue) }
        if diff == 0 { return DueLabel(text: "Hoy", tone: .today) }
        if diff == 1 { return DueLabel(text: "Mañana", tone: .soon) }
        return DueLabel(text: names[weekday], tone: .later)
    }
}

public enum GymText {
    public static let weekdayNames = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]

    public static func daysBetween(_ from: String, _ to: String) -> Int {
        guard let a = Day(key: from), let b = Day(key: to) else { return 0 }
        return b.ordinal - a.ordinal
    }

    public static func ago(_ day: String, today: String) -> String {
        let d = daysBetween(day, today)
        if d <= 0 { return "hoy" }
        if d == 1 { return "ayer" }
        return "hace \(d) días"
    }

    public static func lastLabel(_ day: String?, today: String) -> String {
        guard let day else { return "Aún no la has hecho" }
        let text = ago(day, today: today)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    public static func thousands(_ value: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.groupingSize = 3
        f.groupingSeparator = "."
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func kg(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(format: "%.1f", value)
    }
}
