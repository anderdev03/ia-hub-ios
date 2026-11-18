import XCTest
import FinanceKit
@testable import GymKit

final class GymKitTests: XCTestCase {
    func testMonthGridStartsOnMondayAndMarksToday() {
        let today = Day(key: "2026-11-08")!
        let weeks = MonthGrid.weeks(month: today, today: today, sessions: [])
        XCTAssertEqual(weeks.first?.first?.day.key, "2026-10-26")
        XCTAssertEqual(weeks.count, 6)
        XCTAssertTrue(weeks.flatMap { $0 }.contains { $0.isToday && $0.day == today })
        XCTAssertFalse(weeks[0][0].inMonth)
        XCTAssertTrue(weeks[0][6].inMonth)
    }

    func testMonthGridCountsSessionsPerDay() {
        let today = Day(key: "2026-11-08")!
        let sessions = [
            CalendarSession(id: "1", day: "2026-11-03T08:00:00", routineName: "Empuje"),
            CalendarSession(id: "2", day: "2026-11-03", routineName: nil),
        ]
        let cell = MonthGrid.weeks(month: today, today: today, sessions: sessions).flatMap { $0 }.first { $0.day.key == "2026-11-03" }
        XCTAssertEqual(cell?.sessionCount, 2)
    }

    func testMockHomeIsConsistentWithToday() async throws {
        let today = Day(key: "2026-11-08")!
        let home = try await MockGymRepository().home(today: today)
        XCTAssertEqual(home.recurring.count, 5)
        XCTAssertEqual(home.recurringTotal, home.recurring.filter { $0.status != .skipped }.count)
        XCTAssertEqual(home.weeklyVolume.count, 8)
        XCTAssertEqual(home.weeklyVolume.last?.start, "2026-11-02")
        XCTAssertTrue(home.recurring.allSatisfy { $0.status != .pending })
    }

    func testDecodesContractJSON() throws {
        let json = """
        {"calendar":[{"id":"s1","day":"2026-11-03","routine_name":"Empuje"}],
         "recurring":[{"routine_id":"r1","name":"Empuje","weekday":0,"exercise_count":4,"status":"done","done_day":"2026-11-02","avg_minutes":55,"last_day":null}],
         "weekly_volume":[{"start":"2026-11-02","volume":1200.5}],
         "streak":3,
         "records":[{"id":"p1","exercise":"Press banca","weight_kg":82.5,"reps":6,"day":"2026-11-05"}]}
        """
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let home = try decoder.decode(GymHome.self, from: Data(json.utf8))
        XCTAssertEqual(home.recurring.first?.status, .done)
        XCTAssertEqual(home.recurring.first?.id, "r1:0")
        XCTAssertEqual(home.records.first?.weightKg, 82.5)
        XCTAssertEqual(home.calendar.first?.routineName, "Empuje")
    }

    func testRoutinesTotals() async throws {
        let routines = try await MockGymRepository().routines()
        XCTAssertEqual(routines.first?.totalSets, 14)
    }

    func testDueLabels() {
        let names = GymText.weekdayNames
        XCTAssertEqual(DueLabel.of(weekday: 1, todayIndex: 3, names: names), DueLabel(text: "Sin hacer", tone: .overdue))
        XCTAssertEqual(DueLabel.of(weekday: 3, todayIndex: 3, names: names).tone, .today)
        XCTAssertEqual(DueLabel.of(weekday: 4, todayIndex: 3, names: names).text, "Mañana")
        XCTAssertEqual(DueLabel.of(weekday: 6, todayIndex: 3, names: names).text, "Domingo")
    }

    func testAgoAndKg() {
        XCTAssertEqual(GymText.ago("2026-11-08", today: "2026-11-08"), "hoy")
        XCTAssertEqual(GymText.ago("2026-11-07", today: "2026-11-08"), "ayer")
        XCTAssertEqual(GymText.ago("2026-11-03", today: "2026-11-08"), "hace 5 días")
        XCTAssertEqual(GymText.lastLabel(nil, today: "2026-11-08"), "Aún no la has hecho")
        XCTAssertEqual(GymText.lastLabel("2026-11-07", today: "2026-11-08"), "Ayer")
        XCTAssertEqual(GymText.kg(82.5), "82.5")
        XCTAssertEqual(GymText.kg(80), "80")
    }

    func testMockSetCheckOverridesStatus() async throws {
        let repo = MockGymRepository()
        let today = Day(key: "2026-11-04")!
        try await repo.setCheck(routineId: "r1", weekday: 3, status: .skipped)
        var home = try await repo.home(today: today)
        XCTAssertEqual(home.recurring.first { $0.id == "r1:3" }?.status, .skipped)
        try await repo.setCheck(routineId: "r1", weekday: 3, status: nil)
        home = try await repo.home(today: today)
        XCTAssertEqual(home.recurring.first { $0.id == "r1:3" }?.status, .pending)
    }

    func testRangeFilterAndStats() async throws {
        let today = Day(key: "2026-11-11")!
        let all = try await MockGymRepository().sessions(today: today)
        let week = GymSession.inRange(all, range: .week, today: today)
        XCTAssertTrue(week.allSatisfy { (Day(key: $0.day)!) >= Day(key: "2026-11-09")! })
        XCTAssertEqual(GymSession.inRange(all, range: .all, today: today).count, all.count)
        XCTAssertEqual(SessionStats(week).sessions, week.count)
        XCTAssertLessThanOrEqual(GymSession.inRange(all, range: .month, today: today).count, all.count)
    }

    func testCatalogFilterIgnoresAccentsAndGroups() async throws {
        let items = try await MockGymRepository().catalog()
        XCTAssertEqual(CatalogFilter.apply(items, query: "triceps", category: nil).map(\.name).contains("Fondos"), true)
        XCTAssertEqual(CatalogFilter.apply(items, query: "", category: "core").count, 2)
        XCTAssertEqual(CatalogFilter.groups(items).first?.category, "pecho")
        XCTAssertEqual(CatalogFilter.apply(items, query: "zzz", category: nil).count, 0)
    }

    func testDurationAndProgressRows() async throws {
        XCTAssertEqual(GymFormat.duration(3900), "1 h 5 min")
        XCTAssertEqual(GymFormat.duration(2700), "45 min")
        let data = try await MockGymRepository().progress(range: .all, today: Day(key: "2026-11-11")!)
        XCTAssertEqual(data.rows(.muscles).count, 4)
        XCTAssertEqual(ProgressSection.allCases.count, 3)
    }

    func testLiveSessionFlow() async throws {
        let routine = try await MockGymRepository().routines().first!
        let t0 = Date(timeIntervalSince1970: 1_000)
        var live = LiveSession.start(routine: routine, now: t0)
        XCTAssertEqual(live.totalSets, 14)
        let ex = live.exercises[0]
        XCTAssertEqual(live.toggle(exerciseId: ex.id, setId: ex.sets[0].id), ex.restSeconds)
        XCTAssertEqual(live.doneSets, 1)
        live.setValue(exerciseId: ex.id, setId: ex.sets[1].id, weightKg: 85)
        XCTAssertNotNil(live.toggle(exerciseId: ex.id, setId: ex.sets[1].id))
        XCTAssertTrue(live.exercises[0].sets[1].isRecord)
        XCTAssertFalse(live.exercises[0].sets[0].isRecord)
        live.addSet(exerciseId: ex.id)
        XCTAssertEqual(live.exercises[0].sets.count, 5)
        live.setSkipped(exerciseId: live.exercises[1].id, true)
        XCTAssertEqual(live.totalSets, 14 - live.exercises[1].sets.count + 1)
        let summary = live.summary(now: t0.addingTimeInterval(125))
        XCTAssertEqual(summary.durationSeconds, 125)
        XCTAssertEqual(summary.records.count, 1)
        XCTAssertEqual(summary.volume, Int((80.0 * 8 + 85.0 * 8).rounded()))
        XCTAssertEqual(LiveSession.clock(125), "2:05")
    }

    func testRestTimer() {
        let t0 = Date(timeIntervalSince1970: 500)
        var timer = RestTimer(total: 90, now: t0)
        XCTAssertEqual(timer.left(now: t0.addingTimeInterval(30)), 60)
        timer.pause(now: t0.addingTimeInterval(30))
        XCTAssertEqual(timer.left(now: t0.addingTimeInterval(200)), 60)
        timer.add(15, now: t0.addingTimeInterval(200))
        XCTAssertEqual(timer.left(now: t0.addingTimeInterval(200)), 75)
        timer.resume(now: t0.addingTimeInterval(200))
        XCTAssertEqual(timer.left(now: t0.addingTimeInterval(220)), 55)
        XCTAssertEqual(timer.left(now: t0.addingTimeInterval(400)), 0)
    }

    func testRoutineEditing() async throws {
        let repo = MockGymRepository()
        var routine = try await repo.routines()[0]
        let count = routine.exerciseCount
        routine.addExercise(GymExercise(id: "z", name: "Prueba", category: "core", equipment: "ninguno"), lineId: "lz")
        XCTAssertEqual(routine.exerciseCount, count + 1)
        routine.updateLine(lineId: "lz", sets: 0, reps: 500, restSeconds: 45)
        XCTAssertEqual(routine.exercises.last?.sets, 1)
        XCTAssertEqual(routine.exercises.last?.reps, 100)
        XCTAssertEqual(routine.exercises.last?.restSeconds, 45)
        routine.moveExercise(from: count, to: 0)
        XCTAssertEqual(routine.exercises.first?.id, "lz")
        routine.removeExercise(lineId: "lz")
        XCTAssertEqual(routine.exerciseCount, count)
        routine.toggleWeekday(5)
        routine.toggleWeekday(0)
        XCTAssertEqual(routine.weekdays, [3, 5])
        try await repo.saveRoutine(routine)
        let saved = try await repo.routines()
        XCTAssertEqual(saved[0].weekdays, [3, 5])
        let fresh = Routine(id: "new", name: "Nueva", weekdays: [], exercises: [])
        try await repo.saveRoutine(fresh)
        let four = try await repo.routines().count
        XCTAssertEqual(four, 4)
        try await repo.deleteRoutine(id: "new")
        let three = try await repo.routines().count
        XCTAssertEqual(three, 3)
    }

    func testSessionDetailAndCalendarAlignment() async throws {
        let repo = MockGymRepository()
        let today = Day(key: "2026-11-11")!
        let home = try await repo.home(today: today)
        let sessions = try await repo.sessions(today: today)
        XCTAssertEqual(home.calendar.map(\.id), sessions.map(\.id))
        let detail = try await repo.sessionDetail(id: sessions[0].id, today: today)
        XCTAssertNotNil(detail)
        XCTAssertFalse(detail!.exercises.isEmpty)
        XCTAssertGreaterThan(detail!.volume, 0)
        let missing = try await repo.sessionDetail(id: "nope", today: today)
        XCTAssertNil(missing)
    }

    func testWeekStrip() {
        let today = Day(key: "2026-11-11")!
        XCTAssertEqual(WeekStrip.start(index: 0, today: today).key, "2026-11-09")
        XCTAssertEqual(WeekStrip.start(index: -1, today: today).key, "2026-11-02")
        XCTAssertEqual(WeekStrip.index(of: Day(key: "2026-10-20")!, today: today), -3)
        XCTAssertEqual(WeekStrip.index(of: Day(key: "2026-11-15")!, today: today), 0)
        XCTAssertEqual(WeekStrip.title(index: 0, today: today), "Esta semana")
        XCTAssertEqual(WeekStrip.title(index: -3, today: today), "19 oct – 25 oct")
    }

    func testProgressDetail() async throws {
        let repo = MockGymRepository()
        let today = Day(key: "2026-11-11")!
        for section in ProgressSection.allCases {
            let rows = try await repo.progress(range: .all, today: today).rows(section)
            let detail = try await repo.progressDetail(section: section, id: rows[0].id, range: .all, today: today)
            XCTAssertNotNil(detail)
            XCTAssertFalse(detail!.points.isEmpty)
            XCTAssertNotNil(detail!.best)
        }
        let missing = try await repo.progressDetail(section: .routines, id: "zz", range: .all, today: today)
        XCTAssertNil(missing)
        let flat = ProgressDetail(title: "t", subtitle: "", unit: "kg", metric: "m", points: [ProgressPoint(day: "2026-01-01", value: 100), ProgressPoint(day: "2026-01-08", value: 110)])
        XCTAssertEqual(flat.changePercent, 10)
        XCTAssertEqual(flat.trend, .up)
    }

    func testExerciseImageHelpers() {
        let gif = "https://cdn.example.com/abs/air-bike.gif"
        XCTAssertTrue(ExerciseImage.isGif(gif))
        XCTAssertEqual(ExerciseImage.thumb(gif), "https://cdn.example.com/abs/air-bike.thumb.webp")
        XCTAssertEqual(ExerciseImage.thumb("https://x/y.jpg"), "https://x/y.jpg")
        XCTAssertFalse(ExerciseImage.isGif("https://x/y.jpg"))
    }

    func testMuscleRegions() {
        XCTAssertEqual(MuscleMap.regions(muscles: ["Pecho", "Tríceps", "Pecho"], category: "hombros"), ["chest", "triceps"])
        XCTAssertEqual(MuscleMap.regions(muscles: [], category: "espalda"), ["lats", "midback", "traps"])
        XCTAssertEqual(MuscleMap.regions(muscles: ["Desconocido"], category: "core"), ["abs"])
        XCTAssertEqual(MuscleMap.regions(muscles: [], category: nil), [])
    }

    func testExerciseDecodesWithoutImages() throws {
        let json = #"{"id":"e1","name":"Press","category":"pecho","equipment":"barra"}"#
        let ex = try JSONDecoder().decode(GymExercise.self, from: Data(json.utf8))
        XCTAssertEqual(ex.imageUrls, [])
        let withImages = #"{"id":"e1","name":"Press","category":"pecho","equipment":"barra","image_urls":["a.gif"],"primary_muscles":["Pecho"]}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let full = try decoder.decode(GymExercise.self, from: Data(withImages.utf8))
        XCTAssertEqual(full.imageUrls, ["a.gif"])
        XCTAssertEqual(full.primaryMuscles, ["Pecho"])
    }
}
