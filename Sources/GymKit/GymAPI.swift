import Foundation
import FinanceKit

public struct GymUser: Codable, Equatable, Sendable {
    public let id: String
    public let email: String
    public let name: String?

    public init(id: String, email: String, name: String?) {
        self.id = id
        self.email = email
        self.name = name
    }
}

public struct GymAuth: Codable, Equatable, Sendable {
    public let accessToken: String
    public let expiresAt: String?
    public let user: GymUser

    public init(accessToken: String, expiresAt: String?, user: GymUser) {
        self.accessToken = accessToken
        self.expiresAt = expiresAt
        self.user = user
    }
}

struct Flex: Decodable, Sendable {
    let value: Double

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) {
            value = d
        } else if let s = try? c.decode(String.self), let d = Double(s) {
            value = d
        } else {
            value = 0
        }
    }
}

enum GymTime {
    static func date(_ iso: String?) -> Date? {
        guard let iso else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: iso) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: iso)
    }

    static let madrid = TimeZone(identifier: "Europe/Madrid") ?? .current

    static func day(_ iso: String?) -> String? {
        guard let d = date(iso) else { return nil }
        return Day.today(now: d, timeZone: madrid).key
    }

    static func time(_ iso: String?) -> String {
        guard let d = date(iso) else { return "—" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = madrid
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

struct ExerciseRefDTO: Decodable, Sendable {
    let id: String?
    let name: String
    let category: String
    let equipment: String
    let imageUrls: [String]?
    let primaryMuscles: [String]?
}

struct SessionRowDTO: Decodable, Sendable {
    let id: String
    let startedAt: String?
    let durationSeconds: Int?
    let routineName: String?
    let volume: Flex
    let exerciseCount: Int
    let setCount: Int
    let doneCount: Int
}

struct SetDTO: Decodable, Sendable {
    let id: String
    let setNumber: Int
    let weightKg: Flex
    let reps: Int
    let completed: Bool
    let isRecord: Bool?
}

struct SessionExerciseDTO: Decodable, Sendable {
    let id: String
    let exerciseId: String
    let restSeconds: Int?
    let exercise: ExerciseRefDTO
    let sets: [SetDTO]
}

struct SessionFullDTO: Decodable, Sendable {
    let id: String
    let startedAt: String?
    let durationSeconds: Int?
    let routineId: String?
    let exercises: [SessionExerciseDTO]
}

struct CatalogDTO: Decodable, Sendable {
    let id: String
    let name: String
    let category: String
    let equipment: String
    let kind: String?
    let level: String?
    let primaryMuscles: [String]?
    let imageUrls: [String]?
}

struct ProgressDayDTO: Decodable, Sendable {
    let date: String
    let weight: Double
    let reps: Int
    let e1rm: Double
    let volume: Double
}

struct ExerciseProgressDTO: Decodable, Sendable {
    struct Best: Decodable, Sendable {
        let weight: Double
        let reps: Int
        let e1rm: Double
    }

    let id: String
    let name: String
    let category: String
    let equipment: String
    let days: [ProgressDayDTO]
    let best: Best
    let trend: TrendDirection?
}

struct RoutineProgressDTO: Decodable, Sendable {
    struct Point: Decodable, Sendable {
        let id: String
        let date: String
        let volume: Double
    }

    let id: String
    let name: String
    let sessions: [Point]
    let totalVolume: Double
    let trend: TrendDirection?
}

struct MuscleProgressDTO: Decodable, Sendable {
    struct Week: Decodable, Sendable {
        let date: String
        let value: Double
    }

    let category: String
    let exercises: [ExerciseProgressDTO]
    let volume: Double
    let weekly: [Week]
    let trend: TrendDirection?
}

struct ProgressDTO: Decodable, Sendable {
    let exercises: [ExerciseProgressDTO]
    let routines: [RoutineProgressDTO]
    let muscles: [MuscleProgressDTO]
}

public enum GymMapping {
    static func plural(_ n: Int, _ singular: String, _ plural: String) -> String {
        "\(n) \(n == 1 ? singular : plural)"
    }

    static func kgText(_ value: Double) -> String {
        "\(GymText.thousands(Int(value.rounded()))) kg"
    }

    static func bestLabel(_ best: ExerciseProgressDTO.Best) -> String {
        best.weight > 0 ? "\(GymText.kg(best.weight)) kg × \(best.reps)" : "\(best.reps) reps"
    }

    static func exerciseRow(_ e: ExerciseProgressDTO) -> ProgressRow {
        ProgressRow(
            id: e.id,
            title: e.name,
            subtitle: "\(CatalogFilter.label(e.category)) · \(plural(e.days.count, "sesión", "sesiones"))",
            value: bestLabel(e.best),
            hint: "mejor marca",
            trend: e.trend
        )
    }

    static func routineRow(_ r: RoutineProgressDTO) -> ProgressRow? {
        guard let last = r.sessions.last else { return nil }
        return ProgressRow(
            id: r.id,
            title: r.name,
            subtitle: plural(r.sessions.count, "sesión", "sesiones"),
            value: kgText(last.volume),
            hint: "última sesión",
            trend: r.trend
        )
    }

    static func muscleRow(_ m: MuscleProgressDTO) -> ProgressRow {
        ProgressRow(
            id: m.category,
            title: CatalogFilter.label(m.category),
            subtitle: plural(m.exercises.count, "ejercicio", "ejercicios"),
            value: kgText(m.volume),
            hint: "volumen total",
            trend: m.trend
        )
    }

    static func exerciseDetail(_ e: ExerciseProgressDTO) -> ProgressDetail {
        let weighted = e.best.weight > 0
        let points = e.days.map { ProgressPoint(day: $0.date, value: ((weighted ? $0.e1rm : Double($0.reps)) * 100).rounded() / 100) }
        return ProgressDetail(
            title: e.name,
            subtitle: "\(CatalogFilter.label(e.category)) · \(e.equipment)",
            unit: weighted ? "kg" : "reps",
            metric: weighted ? "1RM estimado" : "Repeticiones",
            points: points,
            stats: StatLineText.exercise(weighted: weighted, bestWeight: e.best.weight, bestReps: e.best.reps, bestE1rm: e.best.e1rm, sessions: e.days.count)
        )
    }

    static func routineDetail(_ r: RoutineProgressDTO) -> ProgressDetail {
        ProgressDetail(
            title: r.name,
            subtitle: plural(r.sessions.count, "sesión", "sesiones"),
            unit: "kg",
            metric: "Volumen por sesión",
            points: r.sessions.map { ProgressPoint(day: $0.date, value: $0.volume) },
            stats: StatLineText.routine(volumes: r.sessions.map(\.volume))
        )
    }

    static func muscleDetail(_ m: MuscleProgressDTO) -> ProgressDetail {
        ProgressDetail(
            title: CatalogFilter.label(m.category),
            subtitle: plural(m.exercises.count, "ejercicio", "ejercicios"),
            unit: "kg",
            metric: "Volumen semanal",
            points: m.weekly.map { ProgressPoint(day: $0.date, value: $0.value) }
        )
    }

    static func session(_ row: SessionRowDTO) -> GymSession? {
        guard let day = GymTime.day(row.startedAt) else { return nil }
        return GymSession(
            id: row.id,
            day: day,
            routineName: row.routineName,
            exerciseCount: row.exerciseCount,
            doneSets: row.doneCount,
            totalSets: row.setCount,
            volume: row.volume.value,
            durationSeconds: row.durationSeconds
        )
    }

    static func detail(_ s: SessionFullDTO, routineName: String?) -> SessionDetail {
        SessionDetail(
            id: s.id,
            day: GymTime.day(s.startedAt) ?? "",
            time: GymTime.time(s.startedAt),
            routineName: routineName,
            durationSeconds: s.durationSeconds,
            exercises: s.exercises.map { ex in
                DetailExercise(
                    id: ex.id,
                    name: ex.exercise.name,
                    category: ex.exercise.category,
                    equipment: ex.exercise.equipment,
                    sets: ex.sets.sorted { $0.setNumber < $1.setNumber }.map {
                        DetailSet(number: $0.setNumber, weightKg: $0.weightKg.value, reps: $0.reps, completed: $0.completed, isRecord: $0.isRecord ?? false)
                    }
                )
            }
        )
    }

    static func catalogItem(_ c: CatalogDTO) -> CatalogExercise {
        CatalogExercise(
            id: c.id,
            name: c.name,
            category: c.category,
            equipment: c.equipment,
            primaryMuscle: c.primaryMuscles?.first ?? "",
            level: c.level ?? "",
            kind: c.kind ?? "",
            imageUrls: c.imageUrls ?? [],
            primaryMuscles: c.primaryMuscles ?? []
        )
    }
}

struct ActiveDTO: Decodable, Sendable {
    let id: String?
    let startedAt: String?
    let routineName: String?
}

struct BestDTO: Decodable, Sendable {
    let w: Double
    let e: Double
}

extension GymMapping {
    static func liveSnapshot(_ dto: SessionFullDTO, routineName: String?, bests: [String: BestDTO]) -> LiveSnapshot {
        let exercises = dto.exercises.map { ex -> LiveExercise in
            let best = bests[ex.id]?.w ?? 0
            let sets = ex.sets.sorted { $0.setNumber < $1.setNumber }.map {
                LiveSet(id: $0.id, weightKg: $0.weightKg.value, reps: $0.reps, completed: $0.completed, isRecord: $0.isRecord ?? false)
            }
            return LiveExercise(
                id: ex.id,
                exercise: GymExercise(
                    id: ex.exercise.id ?? ex.exerciseId,
                    name: ex.exercise.name,
                    category: ex.exercise.category,
                    equipment: ex.exercise.equipment,
                    imageUrls: ex.exercise.imageUrls ?? [],
                    primaryMuscles: ex.exercise.primaryMuscles ?? []
                ),
                restSeconds: ex.restSeconds ?? 90,
                sets: sets,
                previous: best > 0 ? "Mejor · \(GymText.kg(best)) kg" : nil,
                bestKg: best
            )
        }
        let started = GymTime.date(dto.startedAt) ?? Date()
        return LiveSnapshot(
            sessionId: dto.id,
            session: LiveSession(routineName: routineName ?? "Entrenamiento", startedAt: started, exercises: exercises)
        )
    }
}
