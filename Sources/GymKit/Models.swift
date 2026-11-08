import Foundation
import FinanceKit

public struct GymExercise: Codable, Identifiable, Equatable, Sendable {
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
}

public struct RoutineExercise: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let exercise: GymExercise
    public let sets: Int
    public let reps: Int
    public let restSeconds: Int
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
    public let name: String
    public let weekdays: [Int]
    public let exercises: [RoutineExercise]

    public var exerciseCount: Int { exercises.count }
    public var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    public init(id: String, name: String, weekdays: [Int], exercises: [RoutineExercise]) {
        self.id = id
        self.name = name
        self.weekdays = weekdays
        self.exercises = exercises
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

    public init(
        calendar: [CalendarSession],
        recurring: [GymRecurringItem],
        weeklyVolume: [WeekVolume],
        streak: Int,
        records: [RecordItem]
    ) {
        self.calendar = calendar
        self.recurring = recurring
        self.weeklyVolume = weeklyVolume
        self.streak = streak
        self.records = records
    }

    public var recurringDone: Int { recurring.filter { $0.status == .done }.count }
    public var recurringTotal: Int { recurring.filter { $0.status != .skipped }.count }
}

public protocol GymRepository: Sendable {
    func home(today: Day) async throws -> GymHome
    func routines() async throws -> [Routine]
}
