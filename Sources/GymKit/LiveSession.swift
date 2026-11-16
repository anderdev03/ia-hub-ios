import Foundation

public struct LiveSet: Identifiable, Equatable, Sendable {
    public let id: String
    public var weightKg: Double
    public var reps: Int
    public var completed: Bool
    public var isRecord: Bool

    public init(id: String, weightKg: Double, reps: Int, completed: Bool = false, isRecord: Bool = false) {
        self.id = id
        self.weightKg = weightKg
        self.reps = reps
        self.completed = completed
        self.isRecord = isRecord
    }
}

public struct LiveExercise: Identifiable, Equatable, Sendable {
    public let id: String
    public var exercise: GymExercise
    public var restSeconds: Int
    public var sets: [LiveSet]
    public var previous: String?
    public var bestKg: Double
    public var skipped: Bool

    public init(id: String, exercise: GymExercise, restSeconds: Int, sets: [LiveSet], previous: String? = nil, bestKg: Double = 0, skipped: Bool = false) {
        self.id = id
        self.exercise = exercise
        self.restSeconds = restSeconds
        self.sets = sets
        self.previous = previous
        self.bestKg = bestKg
        self.skipped = skipped
    }

    public var doneCount: Int { sets.filter(\.completed).count }
    public var isComplete: Bool { !sets.isEmpty && doneCount == sets.count }
}

public struct RestTimer: Equatable, Sendable {
    public var total: Int
    public var endsAt: Date?
    public var pausedLeft: Int?

    public init(total: Int, now: Date) {
        self.total = total
        endsAt = now.addingTimeInterval(Double(total))
        pausedLeft = nil
    }

    public var running: Bool { endsAt != nil }

    public func left(now: Date) -> Int {
        if let endsAt { return max(0, Int(endsAt.timeIntervalSince(now).rounded(.up))) }
        return pausedLeft ?? 0
    }

    public mutating func pause(now: Date) {
        guard running else { return }
        pausedLeft = left(now: now)
        endsAt = nil
    }

    public mutating func resume(now: Date) {
        guard let pausedLeft, !running else { return }
        endsAt = now.addingTimeInterval(Double(pausedLeft))
        self.pausedLeft = nil
    }

    public mutating func add(_ seconds: Int, now: Date) {
        if let endsAt {
            self.endsAt = max(endsAt, now).addingTimeInterval(Double(seconds))
        } else {
            pausedLeft = (pausedLeft ?? 0) + seconds
        }
        total += seconds
    }
}

public struct LiveSummary: Equatable, Sendable {
    public let routineName: String
    public let durationSeconds: Int
    public let volume: Int
    public let doneSets: Int
    public let totalSets: Int
    public let records: [String]
}

public struct LiveSnapshot: Equatable, Sendable {
    public let sessionId: String
    public let session: LiveSession

    public init(sessionId: String, session: LiveSession) {
        self.sessionId = sessionId
        self.session = session
    }
}

public struct ActiveSession: Equatable, Sendable {
    public let id: String
    public let startedAt: Date
    public let routineName: String?

    public init(id: String, startedAt: Date, routineName: String?) {
        self.id = id
        self.startedAt = startedAt
        self.routineName = routineName
    }
}

public struct LiveSession: Equatable, Sendable {
    public let routineName: String
    public let startedAt: Date
    public var exercises: [LiveExercise]
    private var counter = 0

    public init(routineName: String, startedAt: Date, exercises: [LiveExercise]) {
        self.routineName = routineName
        self.startedAt = startedAt
        self.exercises = exercises
    }

    public static func start(routine: Routine, now: Date) -> LiveSession {
        let lines = routine.exercises.map { line -> LiveExercise in
            let weight = line.lastWeightKg ?? 0
            let sets = (0..<max(line.sets, 1)).map { i in
                LiveSet(id: "\(line.id)-\(i)", weightKg: weight, reps: line.reps)
            }
            let previous = line.lastWeightKg.map { "\(GymText.kg($0)) kg × \(line.reps)" }
            return LiveExercise(
                id: line.id,
                exercise: line.exercise,
                restSeconds: line.restSeconds,
                sets: sets,
                previous: previous,
                bestKg: line.lastWeightKg ?? 0
            )
        }
        return LiveSession(routineName: routine.name, startedAt: now, exercises: lines)
    }

    private func position(_ exerciseId: String) -> Int? {
        exercises.firstIndex { $0.id == exerciseId }
    }

    public mutating func setValue(exerciseId: String, setId: String, weightKg: Double? = nil, reps: Int? = nil) {
        guard let e = position(exerciseId), let s = exercises[e].sets.firstIndex(where: { $0.id == setId }) else { return }
        if let weightKg { exercises[e].sets[s].weightKg = max(0, weightKg) }
        if let reps { exercises[e].sets[s].reps = max(0, reps) }
        refreshRecord(e, s)
    }

    @discardableResult
    public mutating func toggle(exerciseId: String, setId: String) -> Int? {
        guard let e = position(exerciseId), let s = exercises[e].sets.firstIndex(where: { $0.id == setId }) else { return nil }
        exercises[e].sets[s].completed.toggle()
        refreshRecord(e, s)
        return exercises[e].sets[s].completed ? exercises[e].restSeconds : nil
    }

    private mutating func refreshRecord(_ e: Int, _ s: Int) {
        let set = exercises[e].sets[s]
        exercises[e].sets[s].isRecord = set.completed && set.weightKg > exercises[e].bestKg && set.weightKg > 0
    }

    public mutating func addSet(exerciseId: String) {
        guard let e = position(exerciseId) else { return }
        counter += 1
        let last = exercises[e].sets.last
        exercises[e].sets.append(LiveSet(id: "\(exerciseId)-n\(counter)", weightKg: last?.weightKg ?? 0, reps: last?.reps ?? 10))
    }

    public mutating func removeSet(exerciseId: String, setId: String) {
        guard let e = position(exerciseId), exercises[e].sets.count > 1 else { return }
        exercises[e].sets.removeAll { $0.id == setId }
    }

    public mutating func setSkipped(exerciseId: String, _ value: Bool) {
        guard let e = position(exerciseId) else { return }
        exercises[e].skipped = value
    }

    public mutating func addExercise(_ exercise: GymExercise) {
        counter += 1
        let id = "x\(counter)"
        let sets = (0..<3).map { LiveSet(id: "\(id)-\($0)", weightKg: 0, reps: 10) }
        exercises.append(LiveExercise(id: id, exercise: exercise, restSeconds: 90, sets: sets))
    }

    public mutating func swapExercise(exerciseId: String, with exercise: GymExercise) {
        guard let e = position(exerciseId) else { return }
        exercises[e].exercise = exercise
        exercises[e].previous = nil
        exercises[e].bestKg = 0
        for s in exercises[e].sets.indices { refreshRecord(e, s) }
    }

    public var totalSets: Int { exercises.filter { !$0.skipped }.reduce(0) { $0 + $1.sets.count } }
    public var doneSets: Int { exercises.filter { !$0.skipped }.reduce(0) { $0 + $1.doneCount } }

    public var volume: Double {
        exercises.filter { !$0.skipped }.reduce(0) { total, ex in
            total + ex.sets.filter(\.completed).reduce(0) { $0 + $1.weightKg * Double($1.reps) }
        }
    }

    public func elapsed(now: Date) -> Int {
        max(0, Int(now.timeIntervalSince(startedAt)))
    }

    public func summary(now: Date) -> LiveSummary {
        let records = exercises.filter { ex in ex.sets.contains { $0.isRecord } }.map { ex in
            let best = ex.sets.filter(\.isRecord).max { $0.weightKg < $1.weightKg }
            return "\(ex.exercise.name) · \(GymText.kg(best?.weightKg ?? 0)) kg × \(best?.reps ?? 0)"
        }
        return LiveSummary(
            routineName: routineName,
            durationSeconds: elapsed(now: now),
            volume: Int(volume.rounded()),
            doneSets: doneSets,
            totalSets: totalSets,
            records: records
        )
    }

    public static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
