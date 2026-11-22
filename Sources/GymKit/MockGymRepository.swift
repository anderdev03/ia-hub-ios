import Foundation
import FinanceKit

public actor MockGymRepository: GymRepository {
    private var checks: [String: RecurringStatus] = [:]
    private var stored: [Routine]?
    private var live: [String: LiveSession] = [:]
    private var liveCounter = 0

    @discardableResult
    public func saveRoutine(_ routine: Routine) async throws -> Routine {
        var list = try await routines()
        if let i = list.firstIndex(where: { $0.id == routine.id }) { list[i] = routine } else { list.append(routine) }
        stored = list
        return routine
    }

    public func deleteRoutine(id: String) async throws {
        stored = try await routines().filter { $0.id != id }
    }

    public init() {}

    public func setCheck(routineId: String, weekday: Int, status: RecurringStatus?) async throws {
        let key = "\(routineId):\(weekday)"
        if let status { checks[key] = status } else { checks[key] = nil }
    }


    private static let exercises: [GymExercise] = [
        GymExercise(id: "e1", name: "Press banca", category: "pecho", equipment: "barra"),
        GymExercise(id: "e2", name: "Press inclinado con mancuernas", category: "pecho", equipment: "mancuernas"),
        GymExercise(id: "e3", name: "Fondos", category: "tríceps", equipment: "peso corporal"),
        GymExercise(id: "e4", name: "Elevaciones laterales", category: "hombros", equipment: "mancuernas"),
        GymExercise(id: "e5", name: "Dominadas", category: "espalda", equipment: "peso corporal"),
        GymExercise(id: "e6", name: "Remo con barra", category: "espalda", equipment: "barra"),
        GymExercise(id: "e7", name: "Curl con barra", category: "bíceps", equipment: "barra"),
        GymExercise(id: "e8", name: "Sentadilla", category: "piernas", equipment: "barra"),
        GymExercise(id: "e9", name: "Peso muerto rumano", category: "piernas", equipment: "barra"),
        GymExercise(id: "e10", name: "Prensa", category: "piernas", equipment: "máquina"),
    ]

    private static func line(_ id: String, _ index: Int, sets: Int, reps: Int, rest: Int, kg: Double?) -> RoutineExercise {
        RoutineExercise(id: id, exercise: exercises[index], sets: sets, reps: reps, restSeconds: rest, lastWeightKg: kg)
    }

    public func routines() async throws -> [Routine] {
        if let stored { return stored }
        return seed()
    }

    private func seed() -> [Routine] {
        [
            Routine(id: "r1", name: "Empuje", weekdays: [0, 3], exercises: [
                Self.line("l1", 0, sets: 4, reps: 8, rest: 120, kg: 80),
                Self.line("l2", 1, sets: 3, reps: 10, rest: 90, kg: 28),
                Self.line("l3", 3, sets: 4, reps: 15, rest: 60, kg: 10),
                Self.line("l4", 2, sets: 3, reps: 12, rest: 90, kg: nil),
            ]),
            Routine(id: "r2", name: "Tirón", weekdays: [1, 4], exercises: [
                Self.line("l5", 4, sets: 4, reps: 8, rest: 120, kg: nil),
                Self.line("l6", 5, sets: 4, reps: 10, rest: 90, kg: 70),
                Self.line("l7", 6, sets: 3, reps: 12, rest: 60, kg: 35),
            ]),
            Routine(id: "r3", name: "Pierna", weekdays: [2], exercises: [
                Self.line("l8", 7, sets: 5, reps: 5, rest: 150, kg: 100),
                Self.line("l9", 8, sets: 3, reps: 8, rest: 120, kg: 90),
                Self.line("l10", 9, sets: 3, reps: 12, rest: 90, kg: 160),
            ]),
        ]
    }

    public func home(today: Day) async throws -> GymHome {
        let routines = try await routines()
        let todayIndex = today.weekdayMondayFirst
        let monday = today.adding(days: -todayIndex)

        var recurring: [GymRecurringItem] = []
        for r in routines {
            for w in r.weekdays.sorted() {
                var status: RecurringStatus
                var doneDay: String?
                if w < todayIndex {
                    status = .done
                    doneDay = monday.adding(days: w).key
                } else {
                    status = .pending
                }
                if let manual = checks["\(r.id):\(w)"] {
                    status = manual
                    doneDay = nil
                }
                recurring.append(
                    GymRecurringItem(
                        routineId: r.id,
                        name: r.name,
                        weekday: w,
                        exerciseCount: r.exerciseCount,
                        status: status,
                        doneDay: doneDay,
                        avgMinutes: 55,
                        lastDay: monday.adding(days: w - 7).key
                    )
                )
            }
        }

        let calendar = try await sessions(today: today).map {
            CalendarSession(id: $0.id, day: $0.day, routineName: $0.routineName)
        }

        let volumes: [Double] = [8200, 9100, 8700, 10400, 9800, 11200, 10600, 12100]
        let weeklyVolume = volumes.enumerated().map { i, v in
            WeekVolume(start: monday.adding(days: -7 * (volumes.count - 1 - i)).key, volume: v)
        }

        let records = [
            RecordItem(id: "p1", exercise: "Press banca", weightKg: 82.5, reps: 6, day: today.adding(days: -3).key),
            RecordItem(id: "p2", exercise: "Sentadilla", weightKg: 105, reps: 5, day: today.adding(days: -8).key),
            RecordItem(id: "p3", exercise: "Remo con barra", weightKg: 72.5, reps: 8, day: today.adding(days: -11).key),
        ]

        let rolling = ActivityGrid.monday(of: today).adding(days: -7 * (ActivityGrid.rollingWeeks - 1))
        let all = Self.sampleActivity(today: today)
        let years = Set(all.compactMap { Int($0.day.prefix(4)) }).sorted(by: >)
        return GymHome(
            calendar: calendar,
            recurring: recurring,
            weeklyVolume: weeklyVolume,
            streak: 4,
            records: records,
            activityFrom: rolling.key,
            activity: all.filter { $0.day >= rolling.key },
            activityYears: years
        )
    }

    public func activity(year: Int) async throws -> GymActivityYear {
        guard (2000...2100).contains(year) else { throw FinanceError.http(400, "Año no válido") }
        let items = Self.sampleActivity(today: Day.today()).filter { $0.day.hasPrefix("\(year)-") }
        return GymActivityYear(year: year, activityFrom: "\(year)-01-01", activityTo: "\(year)-12-31", activity: items)
    }

    static func sampleActivity(today: Day) -> [GymActivityDay] {
        let items: [GymActivityDay] = (0..<800).compactMap { back in
            let day = today.adding(days: -back)
            let seed = (day.ordinal * 7919 + 13) % 11
            let weekday = day.weekdayMondayFirst
            guard weekday != 5, weekday != 6 || seed < 3, seed < 6 else { return nil }
            let level = 1 + (seed + weekday) % 4
            let sets = 8 + level * 3
            return GymActivityDay(day: day.key, sessions: 1, sets: sets, volumeKg: Double(sets) * 410, level: level)
        }
        return items.reversed()
    }

    public func sessions(today: Day) async throws -> [GymSession] {
        let names = ["Empuje", "Tirón", "Pierna"]
        let counts = [4, 3, 3]
        let offsets = [-1, -3, -4, -6, -8, -10, -11, -13, -15, -18, -20, -22, -25, -28, -35, -49, -63, -80, -110, -150, -220, -300]
        return offsets.enumerated().map { i, off in
            let k = i % 3
            let total = [14, 11, 11][k]
            return GymSession(
                id: "s\(i)",
                day: today.adding(days: off).key,
                routineName: i == 7 ? nil : names[k],
                exerciseCount: counts[k],
                doneSets: i % 5 == 4 ? total - 2 : total,
                totalSets: total,
                volume: Double(7800 + (i * 370) % 4200),
                durationSeconds: 2700 + (i * 240) % 1800
            )
        }
    }

    public func progress(range: GymRange, today: Day) async throws -> ProgressData {
        ProgressData(
            routines: [
                ProgressRow(id: "r1", title: "Empuje", subtitle: "14 sesiones", value: "10.640 kg", hint: "última sesión", trend: .up),
                ProgressRow(id: "r2", title: "Tirón", subtitle: "12 sesiones", value: "9.120 kg", hint: "última sesión", trend: .flat),
                ProgressRow(id: "r3", title: "Pierna", subtitle: "9 sesiones", value: "12.300 kg", hint: "última sesión", trend: .down),
            ],
            muscles: [
                ProgressRow(id: "pecho", title: "Pecho", subtitle: "2 ejercicios", value: "18.450 kg", hint: "volumen total", trend: .up),
                ProgressRow(id: "espalda", title: "Espalda", subtitle: "2 ejercicios", value: "16.200 kg", hint: "volumen total", trend: .up),
                ProgressRow(id: "piernas", title: "Piernas", subtitle: "3 ejercicios", value: "31.900 kg", hint: "volumen total", trend: .flat),
                ProgressRow(id: "hombros", title: "Hombros", subtitle: "1 ejercicio", value: "3.800 kg", hint: "volumen total", trend: .down),
            ],
            exercises: [
                ProgressRow(id: "e1", title: "Press banca", subtitle: "Pecho · 14 sesiones", value: "82.5 kg × 6", hint: "mejor marca", trend: .up),
                ProgressRow(id: "e8", title: "Sentadilla", subtitle: "Piernas · 9 sesiones", value: "105 kg × 5", hint: "mejor marca", trend: .up),
                ProgressRow(id: "e6", title: "Remo con barra", subtitle: "Espalda · 12 sesiones", value: "72.5 kg × 8", hint: "mejor marca", trend: .flat),
                ProgressRow(id: "e5", title: "Dominadas", subtitle: "Espalda · 12 sesiones", value: "12 reps", hint: "mejor marca", trend: .down),
            ]
        )
    }

    public func catalog() async throws -> [CatalogExercise] {
        func e(_ id: String, _ name: String, _ cat: String, _ eq: String, _ muscle: String, _ level: String = "intermedio", _ kind: String = "fuerza") -> CatalogExercise {
            CatalogExercise(id: id, name: name, category: cat, equipment: eq, primaryMuscle: muscle, level: level, kind: kind)
        }
        return [
            e("c1", "Press banca", "pecho", "barra", "pectorales"),
            e("c2", "Press inclinado con mancuernas", "pecho", "mancuernas", "pectorales"),
            e("c3", "Aperturas en polea", "pecho", "polea", "pectorales"),
            e("c4", "Flexiones", "pecho", "peso corporal", "pectorales", "principiante"),
            e("c5", "Dominadas", "espalda", "peso corporal", "dorsales"),
            e("c6", "Remo con barra", "espalda", "barra", "dorsales"),
            e("c7", "Jalón al pecho", "espalda", "polea", "dorsales", "principiante"),
            e("c8", "Press militar", "hombros", "barra", "deltoides"),
            e("c9", "Elevaciones laterales", "hombros", "mancuernas", "deltoides", "principiante"),
            e("c10", "Pájaros", "hombros", "mancuernas", "deltoides"),
            e("c11", "Curl con barra", "bíceps", "barra", "bíceps", "principiante"),
            e("c12", "Curl martillo", "bíceps", "mancuernas", "bíceps", "principiante"),
            e("c13", "Fondos", "tríceps", "peso corporal", "tríceps"),
            e("c14", "Extensión en polea", "tríceps", "polea", "tríceps", "principiante"),
            e("c15", "Sentadilla", "piernas", "barra", "cuádriceps"),
            e("c16", "Peso muerto rumano", "piernas", "barra", "isquiotibiales"),
            e("c17", "Prensa", "piernas", "máquina", "cuádriceps", "principiante"),
            e("c18", "Zancadas", "piernas", "mancuernas", "glúteos"),
            e("c19", "Curl de muñeca", "antebrazo", "barra", "antebrazo", "principiante"),
            e("c20", "Plancha", "core", "peso corporal", "abdominales", "principiante", "estático"),
            e("c21", "Elevación de piernas", "core", "peso corporal", "abdominales"),
        ]
    }

    public func sessionDetail(id: String, today: Day) async throws -> SessionDetail? {
        guard let session = try await sessions(today: today).first(where: { $0.id == id }) else { return nil }
        let routines = try await routines()
        let routine = routines.first { $0.name == session.routineName } ?? routines[0]
        var heaviest = 0.0
        let exercises = routine.exercises.enumerated().map { exIndex, line -> DetailExercise in
            let base = line.lastWeightKg ?? 0
            let sets = (0..<line.sets).map { i -> DetailSet in
                let weight = base == 0 ? 0 : base + (i == line.sets - 1 ? 2.5 : 0)
                let done = !(session.doneSets < session.totalSets && exIndex == routine.exercises.count - 1 && i == line.sets - 1)
                let record = done && exIndex == 0 && i == line.sets - 1 && weight > heaviest
                if exIndex == 0 { heaviest = max(heaviest, weight) }
                return DetailSet(number: i + 1, weightKg: weight, reps: line.reps, completed: done, isRecord: record)
            }
            return DetailExercise(id: line.id, name: line.exercise.name, category: line.exercise.category, equipment: line.exercise.equipment, sets: sets)
        }
        return SessionDetail(
            id: session.id,
            day: session.day,
            time: "18:30",
            routineName: session.routineName,
            durationSeconds: session.durationSeconds,
            exercises: exercises
        )
    }

    public func progressDetail(section: ProgressSection, id: String, range: GymRange, today: Day) async throws -> ProgressDetail? {
        guard let row = try await progress(range: range, today: today).rows(section).first(where: { $0.id == id }) else { return nil }
        let all = try await sessions(today: today).reversed()
        let wanted: [GymSession]
        switch section {
        case .routines: wanted = all.filter { $0.routineName == row.title }
        case .muscles, .exercises: wanted = Array(all.suffix(12))
        }
        guard !wanted.isEmpty else { return nil }
        let salt = Double(row.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 7)
        let points = wanted.enumerated().map { i, session -> ProgressPoint in
            let value: Double
            switch section {
            case .routines: value = session.volume
            case .muscles: value = 2800 + Double(i) * 160 + (i % 3 == 0 ? -220 : 120)
            case .exercises: value = 60 + salt + Double(i) * 1.8 + (i % 4 == 0 ? -2.5 : 0)
            }
            return ProgressPoint(day: session.day, value: value)
        }
        let unit = "kg"
        let metric = section == .exercises ? "Mejor serie" : "Volumen por sesión"
        return ProgressDetail(title: row.title, subtitle: row.subtitle, unit: unit, metric: metric, points: points)
    }

    public func startSession(routineId: String?) async throws -> LiveSnapshot {
        let routine = try await routines().first { $0.id == routineId } ?? Routine(id: "free", name: "Entrenamiento", weekdays: [], exercises: [])
        liveCounter += 1
        let id = "live-\(liveCounter)"
        let session = LiveSession.start(routine: routine, now: Date())
        live[id] = session
        return LiveSnapshot(sessionId: id, session: session)
    }

    public func liveSnapshot(sessionId: String) async throws -> LiveSnapshot {
        guard let session = live[sessionId] else { throw GymMockError.notFound }
        return LiveSnapshot(sessionId: sessionId, session: session)
    }

    public func activeSession() async throws -> ActiveSession? {
        guard let id = live.keys.sorted().last, let session = live[id] else { return nil }
        return ActiveSession(id: id, startedAt: session.startedAt, routineName: session.routineName)
    }

    private func owner(ofSet setId: String) -> (String, Int, Int)? {
        for (id, session) in live {
            for (e, exercise) in session.exercises.enumerated() {
                if let s = exercise.sets.firstIndex(where: { $0.id == setId }) { return (id, e, s) }
            }
        }
        return nil
    }

    public func saveSet(setId: String, weightKg: Double, reps: Int, completed: Bool) async throws {
        guard let (id, e, s) = owner(ofSet: setId), var session = live[id] else { throw GymMockError.notFound }
        let exerciseId = session.exercises[e].id
        session.setValue(exerciseId: exerciseId, setId: setId, weightKg: weightKg, reps: reps)
        if session.exercises[e].sets[s].completed != completed { session.toggle(exerciseId: exerciseId, setId: setId) }
        live[id] = session
    }

    public func addSet(sessionExerciseId: String) async throws {
        for (id, var session) in live where session.exercises.contains(where: { $0.id == sessionExerciseId }) {
            session.addSet(exerciseId: sessionExerciseId)
            live[id] = session
        }
    }

    public func removeSet(setId: String) async throws {
        guard let (id, e, _) = owner(ofSet: setId), var session = live[id] else { return }
        session.removeSet(exerciseId: session.exercises[e].id, setId: setId)
        live[id] = session
    }

    public func addSessionExercise(sessionId: String, exerciseId: String) async throws {
        guard var session = live[sessionId] else { throw GymMockError.notFound }
        let item = try await catalog().first { $0.id == exerciseId }
        let exercise = GymExercise(id: exerciseId, name: item?.name ?? "Ejercicio", category: item?.category ?? "", equipment: item?.equipment ?? "")
        session.addExercise(exercise)
        live[sessionId] = session
    }

    public func swapSessionExercise(sessionExerciseId: String, exerciseId: String) async throws {
        let item = try await catalog().first { $0.id == exerciseId }
        let exercise = GymExercise(id: exerciseId, name: item?.name ?? "Ejercicio", category: item?.category ?? "", equipment: item?.equipment ?? "")
        for (id, var session) in live where session.exercises.contains(where: { $0.id == sessionExerciseId }) {
            session.swapExercise(exerciseId: sessionExerciseId, with: exercise)
            live[id] = session
        }
    }

    public func finishSession(id: String, durationSeconds: Int) async throws {
        live[id] = nil
    }

    public func discardSession(id: String) async throws {
        live[id] = nil
    }
}

public enum GymMockError: Error {
    case notFound
}
