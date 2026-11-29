import Foundation
import FinanceKit

struct MockSet {
    let date: String
    let exerciseId: String
    let weight: Double
    let reps: Int
}

enum MockStrengthEngine {
    struct Profile {
        let id: String
        let name: String
        let category: String
        let equipment: String
        let muscles: [String]
        let base: Double
        let step: Double
        let reps: [Int]
    }

    static let muscleLabels: [String: String] = [
        "abdominals": "Abdominales", "abductors": "Abductores", "adductors": "Aductores", "biceps": "Bíceps",
        "calves": "Gemelos", "chest": "Pecho", "forearms": "Antebrazos", "glutes": "Glúteos",
        "hamstrings": "Isquiotibiales", "lats": "Dorsales", "lower back": "Lumbar", "middle back": "Espalda media",
        "neck": "Cuello", "quadriceps": "Cuádriceps", "shoulders": "Hombros", "traps": "Trapecios", "triceps": "Tríceps",
    ]

    static let muscleCategory: [String: String] = [
        "abdominals": "core", "abductors": "piernas", "adductors": "piernas", "biceps": "bíceps",
        "calves": "piernas", "chest": "pecho", "forearms": "antebrazo", "glutes": "piernas",
        "hamstrings": "piernas", "lats": "espalda", "lower back": "espalda", "middle back": "espalda",
        "neck": "hombros", "quadriceps": "piernas", "shoulders": "hombros", "traps": "espalda", "triceps": "tríceps",
    ]

    static let repRanges: [(key: String, label: String, min: Int, max: Int)] = [
        ("1", "1 rep", 1, 1),
        ("2-3", "2-3 reps", 2, 3),
        ("4-6", "4-6 reps", 4, 6),
        ("7-10", "7-10 reps", 7, 10),
        ("11-15", "11-15 reps", 11, 15),
        ("16+", "16+ reps", 16, Int.max),
    ]

    static let maxRepsForE1rm = 12

    static let profiles: [Profile] = [
        Profile(id: "e1", name: "Press banca", category: "pecho", equipment: "Barra", muscles: ["chest", "triceps", "shoulders"], base: 62.5, step: 1.25, reps: [8, 6, 5, 12]),
        Profile(id: "e8", name: "Sentadilla", category: "piernas", equipment: "Barra", muscles: ["quadriceps", "glutes"], base: 80, step: 2.5, reps: [5, 5, 8, 3]),
        Profile(id: "e6", name: "Remo con barra", category: "espalda", equipment: "Barra", muscles: ["lats", "middle back", "biceps"], base: 55, step: 1.25, reps: [8, 8, 10, 6]),
        Profile(id: "e9", name: "Peso muerto rumano", category: "piernas", equipment: "Barra", muscles: ["hamstrings", "glutes", "lower back"], base: 70, step: 2.5, reps: [10, 8, 8]),
        Profile(id: "e4", name: "Elevaciones laterales", category: "hombros", equipment: "Mancuernas", muscles: ["shoulders"], base: 7.5, step: 0.5, reps: [15, 12, 12, 20]),
        Profile(id: "e7", name: "Curl con barra", category: "bíceps", equipment: "Barra", muscles: ["biceps", "forearms"], base: 25, step: 1.25, reps: [10, 10, 8]),
        Profile(id: "e5", name: "Dominadas", category: "espalda", equipment: "Peso corporal", muscles: [], base: 0, step: 0, reps: [8, 7, 6]),
    ]

    static let slots: [[String]] = [["e1", "e4", "e5"], ["e6", "e7", "e5"], ["e8", "e9"]]

    static func sets(today: Day, offsets: [Int]) -> [MockSet] {
        var out: [MockSet] = []
        let total = offsets.count
        for (i, off) in offsets.enumerated() {
            let slot = slots[i % 3]
            for (position, id) in slot.enumerated() {
                guard let p = profiles.first(where: { $0.id == id }) else { continue }
                let progress = Double(total - 1 - i)
                let weight = p.base == 0 ? 0 : (p.base + p.step * progress * 0.6 + (position == 0 && i % 4 == 0 ? p.step : 0))
                for (n, reps) in p.reps.enumerated() {
                    out.append(MockSet(date: today.adding(days: off).key, exerciseId: id, weight: weight - (n == 3 ? p.step * 4 : 0), reps: reps))
                }
            }
        }
        return out
    }

    static func e1rm(_ weight: Double, _ reps: Int) -> Double {
        weight * (1 + Double(reps) / 30)
    }

    static func round1(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    static func options(_ sets: [MockSet]) -> [StrengthOption] {
        var days: [String: Set<String>] = [:]
        for s in sets where s.weight > 0 && s.reps > 0 && s.reps <= maxRepsForE1rm {
            days[s.exerciseId, default: []].insert(s.date)
        }
        return profiles.compactMap { p -> StrengthOption? in
            guard let count = days[p.id]?.count else { return nil }
            return StrengthOption(
                id: p.id,
                name: p.name,
                category: p.category,
                equipment: p.equipment,
                imageUrls: [],
                primaryMuscles: p.muscles.compactMap { muscleLabels[$0] },
                sessions: count
            )
        }
        .sorted { $0.sessions != $1.sessions ? $0.sessions > $1.sessions : $0.name < $1.name }
    }

    static func strength(_ all: [MockSet], exerciseId: String?, from: Day?) -> StrengthData {
        let list = options(all)
        guard let option = list.first(where: { $0.id == exerciseId }) ?? list.first else { return .empty }
        let ref = StrengthExerciseRef(id: option.id, name: option.name, category: option.category, equipment: option.equipment)
        let sets = all
            .filter { $0.exerciseId == option.id && $0.weight > 0 && $0.reps > 0 && (from == nil || $0.date >= from!.key) }
            .sorted { $0.date < $1.date }

        var days: [String: StrengthPoint] = [:]
        for s in sets where s.reps <= maxRepsForE1rm {
            let value = e1rm(s.weight, s.reps)
            if days[s.date] == nil || value > days[s.date]!.e1rm {
                days[s.date] = StrengthPoint(date: s.date, e1rm: value, weight: s.weight, reps: s.reps)
            }
        }
        let curve = days.values.sorted { $0.date < $1.date }.map { StrengthPoint(date: $0.date, e1rm: round1($0.e1rm), weight: $0.weight, reps: $0.reps) }

        var records: [RepRecord] = []
        for r in repRanges {
            var best: MockSet?
            for s in sets where s.reps >= r.min && s.reps <= r.max {
                if let b = best {
                    if s.weight > b.weight || (s.weight == b.weight && s.reps > b.reps) { best = s }
                } else {
                    best = s
                }
            }
            if let best { records.append(RepRecord(range: r.key, label: r.label, weight: best.weight, reps: best.reps, date: best.date)) }
        }

        return StrengthData(
            exercises: list,
            exerciseId: option.id,
            exercise: ref,
            curve: curve,
            records: records,
            bestE1rm: curve.map(\.e1rm).max() ?? 0
        )
    }

    static func muscleVolume(_ all: [MockSet], from: Day?) -> MuscleVolumeData {
        var map: [String: (label: String, category: String, sets: Int, volume: Double)] = [:]
        var order: [String] = []
        var totalSets = 0
        var totalVolume = 0.0
        for s in all where from == nil || s.date >= from!.key {
            guard let p = profiles.first(where: { $0.id == s.exerciseId }) else { continue }
            let keys = p.muscles.isEmpty ? ["cat:\(p.category)"] : p.muscles
            let volume = s.weight * Double(s.reps)
            for key in keys {
                let isCategory = key.hasPrefix("cat:")
                let category = isCategory ? String(key.dropFirst(4)) : (muscleCategory[key] ?? p.category)
                let label = isCategory ? CatalogFilter.label(category) : (muscleLabels[key] ?? key)
                var current = map[key] ?? (label, category, 0, 0)
                if map[key] == nil { order.append(key) }
                current.sets += 1
                current.volume += volume
                map[key] = current
                totalSets += 1
                totalVolume += volume
            }
        }
        let items = order.compactMap { key -> MuscleVolumeItem? in
            guard let v = map[key] else { return nil }
            return MuscleVolumeItem(
                muscle: key,
                label: v.label,
                category: v.category,
                sets: v.sets,
                volumeKg: v.volume.rounded(),
                percent: totalSets > 0 ? round1(Double(v.sets) / Double(totalSets) * 100) : 0
            )
        }
        .sorted { $0.sets != $1.sets ? $0.sets > $1.sets : $0.volumeKg > $1.volumeKg }
        return MuscleVolumeData(muscles: items, totalSets: totalSets, totalVolumeKg: totalVolume.rounded())
    }
}

extension MockGymRepository {
    static let sessionOffsets = [-1, -3, -4, -6, -8, -10, -11, -13, -15, -18, -20, -22, -25, -28, -35, -49, -63, -80, -110, -150, -220, -300]

    public func strength(exerciseId: String?, range: GymRange, today: Day) async throws -> StrengthData {
        let all = MockStrengthEngine.sets(today: today, offsets: Self.sessionOffsets)
        return MockStrengthEngine.strength(all, exerciseId: exerciseId, from: range.from(today: today))
    }

    public func muscleVolume(range: GymRange, today: Day) async throws -> MuscleVolumeData {
        let all = MockStrengthEngine.sets(today: today, offsets: Self.sessionOffsets)
        return MockStrengthEngine.muscleVolume(all, from: range.from(today: today))
    }
}

extension MockStrengthEngine {
    static func report(_ all: [MockSet], month: String) -> GymMonthlyReport {
        let previousMonth = ReportMonth.shift(month, by: -1)
        func inMonth(_ key: String) -> (MockSet) -> Bool { { $0.date.hasPrefix("\(key)-") } }
        func totals(_ key: String) -> GymMonthTotals {
            let sets = all.filter(inMonth(key))
            let days = Set(sets.map(\.date))
            return GymMonthTotals(
                sessions: days.count,
                totalSeconds: days.count * 3_600,
                volumeKg: sets.reduce(0) { $0 + $1.weight * Double($1.reps) }.rounded(),
                trainingDays: days.count
            )
        }
        let current = totals(month)
        let prior = all.filter { $0.date < "\(month)-" }
        let currentSets = all.filter(inMonth(month))
        var records: [ReportRecord] = []
        for p in profiles {
            let before = prior.filter { $0.exerciseId == p.id && $0.weight > 0 }
            guard !before.isEmpty else { continue }
            for r in repRanges {
                func inRange(_ s: MockSet) -> Bool { s.reps >= r.min && s.reps <= r.max }
                func better(_ a: MockSet, _ b: MockSet) -> Bool { a.weight > b.weight || (a.weight == b.weight && a.reps > b.reps) }
                guard let best = currentSets.filter({ $0.exerciseId == p.id && $0.weight > 0 && inRange($0) }).reduce(nil, { (acc: MockSet?, s: MockSet) in acc.map { better(s, $0) ? s : $0 } ?? s }) else { continue }
                if let old = before.filter(inRange).reduce(nil, { (acc: MockSet?, s: MockSet) in acc.map { better(s, $0) ? s : $0 } ?? s }), !better(best, old) { continue }
                records.append(ReportRecord(exerciseId: p.id, exerciseName: p.name, range: r.key, label: r.label, weight: best.weight, reps: best.reps, e1rm: round1(e1rm(best.weight, best.reps)), date: best.date))
            }
        }
        records.sort { $0.date != $1.date ? $0.date > $1.date : ($0.exerciseName != $1.exerciseName ? $0.exerciseName < $1.exerciseName : $0.range < $1.range) }
        let previousSets = Dictionary(uniqueKeysWithValues: muscleVolume(all.filter(inMonth(previousMonth)), from: nil).muscles.map { ($0.muscle, $0.sets) })
        let volume = muscleVolume(currentSets, from: nil)
        return GymMonthlyReport(
            month: month,
            previousMonth: previousMonth,
            sessions: current.sessions,
            totalSeconds: current.totalSeconds,
            volumeKg: current.volumeKg,
            trainingDays: current.trainingDays,
            previous: totals(previousMonth),
            records: records,
            muscles: volume.muscles.map {
                ReportMuscle(muscle: $0.muscle, label: $0.label, category: $0.category, sets: $0.sets, volumeKg: $0.volumeKg, percent: $0.percent, previousSets: previousSets[$0.muscle] ?? 0)
            },
            totalSets: volume.totalSets
        )
    }
}

extension MockGymRepository {
    public func monthlyReport(month: String?) async throws -> GymMonthlyReport {
        let today = Day.today()
        let key = month ?? ReportMonth.current(today: today)
        guard ReportMonth.isValid(key), key <= ReportMonth.current(today: today) else { throw FinanceError.http(400, "Mes no válido") }
        let all = MockStrengthEngine.sets(today: today, offsets: Self.sessionOffsets)
        return MockStrengthEngine.report(all, month: key)
    }
}
