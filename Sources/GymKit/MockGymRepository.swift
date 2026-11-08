import FinanceKit

public struct MockGymRepository: GymRepository {
    public init() {}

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
                let status: RecurringStatus
                var doneDay: String?
                if w < todayIndex {
                    status = (r.id == "r2" && w == 4) ? .skipped : .done
                    if status == .done { doneDay = monday.adding(days: w).key }
                } else {
                    status = .pending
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

        let names = ["Empuje", "Tirón", "Pierna"]
        let offsets = [-1, -3, -4, -6, -8, -10, -11, -13, -15, -18, -20, -22, -25, -28]
        let calendar = offsets.enumerated().map { i, off in
            CalendarSession(id: "s\(i)", day: today.adding(days: off).key, routineName: names[i % 3])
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

        return GymHome(calendar: calendar, recurring: recurring, weeklyVolume: weeklyVolume, streak: 4, records: records)
    }
}
