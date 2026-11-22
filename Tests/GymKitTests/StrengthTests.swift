import XCTest
import FinanceKit
@testable import GymKit

private func json(_ text: String, status: Int = 200) -> HTTPResponse {
    HTTPResponse(status: status, data: Data(text.utf8))
}

private let strengthJSON = #"""
{"exercises":[{"id":"e1","name":"Press banca","category":"pecho","equipment":"Barra","image_urls":["https://x/y.gif"],"primary_muscles":["Pecho"],"sessions":40},{"id":"e2","name":"Remo","category":"espalda","equipment":"Barra","sessions":3}],
"exercise_id":"e1","exercise":{"id":"e1","name":"Press banca","category":"pecho","equipment":"Barra"},
"curve":[{"date":"2025-06-03","e1rm":86.7,"weight":75,"reps":6}],
"records":[{"range":"4-6","label":"4-6 reps","weight":80,"reps":5,"date":"2025-08-12"}],
"best_e1rm":93.3}
"""#

final class StrengthTests: XCTestCase {
    private func client(_ recorder: Recorder, _ handler: @escaping @Sendable (HTTPRequest) -> HTTPResponse) async throws -> GymClient {
        let c = GymClient(baseURL: URL(string: "https://example.com/api/mobile")!, transport: FakeTransport(recorder: recorder, handler: handler))
        await c.restore(accessToken: "tok", credentials: Credentials(email: "a@b.c", password: "x"))
        return c
    }

    func testStrengthDecodesAndSendsQuery() async throws {
        let rec = Recorder()
        let c = try await client(rec) { _ in json(strengthJSON) }
        let today = Day(key: "2026-11-22")!
        let data = try await c.strength(exerciseId: "e1", range: .month, today: today)
        XCTAssertEqual(data.exerciseId, "e1")
        XCTAssertEqual(data.exercises.count, 2)
        XCTAssertEqual(data.exercises[0].imageUrls, ["https://x/y.gif"])
        XCTAssertEqual(data.exercises[1].imageUrls, [])
        XCTAssertEqual(data.exercises[1].primaryMuscles, [])
        XCTAssertEqual(data.curve.first?.e1rm, 86.7)
        XCTAssertEqual(data.records.first?.range, "4-6")
        XCTAssertEqual(data.bestE1rm, 93.3)
        let request = try XCTUnwrap(rec.requests.last)
        XCTAssertEqual(request.url.path, "/api/mobile/progress/strength")
        let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "exercise_id" }?.value, "e1")
        XCTAssertEqual(items.first { $0.name == "from" }?.value, "2026-10-24")
    }

    func testStrengthOmitsEmptyParameters() async throws {
        let rec = Recorder()
        let c = try await client(rec) { _ in json(#"{"exercises":[],"exercise_id":null,"exercise":null,"curve":[],"records":[],"best_e1rm":0}"#) }
        let data = try await c.strength(exerciseId: nil, range: .all, today: Day(key: "2026-11-22")!)
        XCTAssertNil(data.exercise)
        XCTAssertNil(data.exerciseId)
        XCTAssertEqual(data.curveMessage, "No hay datos en este rango.")
        XCTAssertNil(rec.requests.last?.url.query)
    }

    func testMuscleVolumeDecodesAndSendsFrom() async throws {
        let rec = Recorder()
        let c = try await client(rec) { _ in
            json(#"{"muscles":[{"muscle":"chest","label":"Pecho","category":"pecho","sets":120,"volume_kg":48200,"percent":18.4},{"muscle":"cat:core","label":"Core","category":"core","sets":4,"volume_kg":0,"percent":0.6}],"total_sets":652,"total_volume_kg":210400}"#)
        }
        let data = try await c.muscleVolume(range: .year, today: Day(key: "2026-11-22")!)
        XCTAssertEqual(data.muscles.count, 2)
        XCTAssertEqual(data.muscles[0].volumeKg, 48200)
        XCTAssertEqual(data.totalSets, 652)
        XCTAssertEqual(data.totalVolumeKg, 210400)
        XCTAssertEqual(data.muscles[0].summary, "120 series · 48.200 kg · 18,4 %")
        XCTAssertEqual(rec.requests.last?.url.path, "/api/mobile/progress/muscle-volume")
        XCTAssertEqual(rec.requests.last?.url.query, "from=2025-11-23")
    }

    func testBestE1rmDecodesWithEitherSnakeCaseConversion() throws {
        let body = #"{"exercises":[],"exercise_id":null,"exercise":null,"curve":[],"records":[],"%@":93.3}"#
        let plain = JSONDecoder()
        for key in ["bestE1rm", "bestE1Rm"] {
            let data = Data(String(format: body, key).utf8)
            XCTAssertEqual(try plain.decode(StrengthData.self, from: data).bestE1rm, 93.3)
        }
        XCTAssertEqual(MuscleFormat.int(8200), "8.200")
        XCTAssertEqual(MuscleFormat.int(210400), "210.400")
        XCTAssertEqual(MuscleFormat.int(950), "950")
    }

    func testAxisUsesRealTimeScaleAndYearOnlyWhenNeeded() throws {
        let short = try XCTUnwrap(StrengthAxis.make(dates: ["2026-03-01", "2026-03-31", "2026-03-11"]))
        XCTAssertFalse(short.withYear)
        XCTAssertEqual(short.ticks.count, 5)
        XCTAssertEqual(short.ticks.first, short.min)
        XCTAssertEqual(short.ticks.last, short.max)
        XCTAssertEqual(short.label(short.min), "1 mar")
        let across = try XCTUnwrap(StrengthAxis.make(dates: ["2025-12-20", "2026-01-10"]))
        XCTAssertTrue(across.withYear)
        XCTAssertEqual(across.label(across.min), "20 dic 25")
        let long = try XCTUnwrap(StrengthAxis.make(dates: ["2026-01-01", "2026-12-31"]))
        XCTAssertFalse(long.withYear)
        let single = try XCTUnwrap(StrengthAxis.make(dates: ["2026-05-05"]))
        XCTAssertEqual(single.ticks, [single.min])
        XCTAssertNil(StrengthAxis.make(dates: []))
        XCTAssertEqual(StrengthAxis.longLabel("2026-03-01"), "1 de marzo de 2026")
        XCTAssertEqual(StrengthAxis.recordDate("2025-08-12"), "12/08/2025")
    }

    func testPickerFiltersSortsAndCountsChips() {
        let items = [
            StrengthOption(id: "1", name: "Press banca", category: "pecho", equipment: "Barra", sessions: 10),
            StrengthOption(id: "2", name: "Aperturas", category: "pecho", equipment: "Polea", sessions: 10),
            StrengthOption(id: "3", name: "Sentadilla", category: "piernas", equipment: "Barra", sessions: 30),
            StrengthOption(id: "4", name: "Ñoqui raro", category: "otros", equipment: "Máquina", sessions: 1),
        ]
        XCTAssertEqual(ExercisePicker.apply(items, query: "", category: nil, sort: .sessions).map(\.id), ["3", "2", "1", "4"])
        XCTAssertEqual(ExercisePicker.apply(items, query: "", category: nil, sort: .name).map(\.id), ["2", "4", "1", "3"])
        XCTAssertEqual(ExercisePicker.apply(items, query: "PRESS", category: nil, sort: .sessions).map(\.id), ["1"])
        XCTAssertEqual(ExercisePicker.apply(items, query: "polea", category: nil, sort: .sessions).map(\.id), ["2"])
        XCTAssertEqual(ExercisePicker.apply(items, query: "", category: "pecho", sort: .sessions).map(\.id), ["2", "1"])
        XCTAssertEqual(ExercisePicker.apply(items, query: "sentadílla", category: nil, sort: .sessions).map(\.id), ["3"])
        let chips = ExercisePicker.chips(items)
        XCTAssertEqual(chips.map(\.label), ["Todas", "Pecho", "Piernas", "Otros"])
        XCTAssertEqual(chips.map(\.count), [4, 2, 1, 1])
        XCTAssertNil(chips[0].value)
        XCTAssertEqual(ExercisePicker.caption(total: 4, shown: 2, filtering: true), "2 de 4 ejercicios")
        XCTAssertEqual(ExercisePicker.caption(total: 4, shown: 4, filtering: false), "4 ejercicios con series con peso")
        XCTAssertEqual(ExercisePicker.emptyMessage(query: " x "), "Ningún ejercicio coincide con “x”.")
        XCTAssertEqual(ExerciseSort.sessions.toggled, .name)
    }

    func testSVGParserReadsMoveLineCurveClose() {
        let commands = SVGPathParser.parse("M342,102 C364,100 384,108 388,130 L350,-142 Z")
        XCTAssertEqual(commands, [.move(342, 102), .curve(364, 100, 384, 108, 388, 130), .line(350, -142), .close])
        for region in BodyMap.regions.values {
            for path in region.paths + region.extraPaths {
                let parsed = SVGPathParser.parse(path)
                XCTAssertEqual(parsed.first, parsed.first.flatMap { if case .move = $0 { return $0 } else { return nil } })
                XCTAssertEqual(parsed.last, .close)
            }
        }
        for path in BodyMap.body {
            XCTAssertEqual(SVGPathParser.parse(path).last, .close)
        }
    }

    func testBodyLayoutHighlightsAndPlacesCallouts() {
        func item(_ muscle: String, _ sets: Int) -> MuscleVolumeItem {
            MuscleVolumeItem(muscle: muscle, label: muscle, category: "x", sets: sets, volumeKg: 100, percent: 1)
        }
        let layout = BodyMap.layout([item("chest", 100), item("shoulders", 50), item("lats", 10), item("cat:core", 5), item("biceps", 1)])
        XCTAssertEqual(layout.highlights.filter { $0.muscle == "shoulders" }.map(\.view), [.front, .back])
        XCTAssertFalse(layout.highlights.contains { $0.muscle == "cat:core" })
        XCTAssertEqual(layout.highlights.first { $0.muscle == "chest" }?.opacity ?? 0, 0.95, accuracy: 0.0001)
        XCTAssertEqual(layout.highlights.first { $0.muscle == "lats" }?.opacity ?? 0, 0.25 + 0.7 * 0.1, accuracy: 0.0001)
        XCTAssertEqual(Set(layout.left.map(\.item.muscle)), ["chest", "shoulders", "biceps"])
        XCTAssertEqual(layout.right.map(\.item.muscle), ["lats"])
        XCTAssertEqual(layout.left.first { $0.item.muscle == "chest" }?.anchorX ?? 0, 600 - 326 - 30, accuracy: 0.0001)
        XCTAssertEqual(layout.right[0].anchorX, 328 + 230, accuracy: 0.0001)
        let ys = layout.left.map(\.boxY)
        XCTAssertEqual(ys, ys.sorted())
        for (a, b) in zip(layout.left, layout.left.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b.boxY - a.boxY, BodyMap.boxHeight + BodyMap.calloutGap - 0.0001)
        }
        XCTAssertTrue(layout.left.allSatisfy { $0.boxY >= 0 && $0.boxY <= BodyMap.viewHeight - BodyMap.boxHeight })
    }

    func testCalloutsStackedAtTheBottomStayInsideTheView() {
        let items = (0..<8).map { MuscleVolumeItem(muscle: "m\($0)", label: "", category: "", sets: 1, volumeKg: 0, percent: 0) }
        let placed = BodyMap.place(items.map { ($0, 0.0, 530.0) })
        XCTAssertTrue(placed.allSatisfy { $0.boxY <= BodyMap.viewHeight - BodyMap.boxHeight })
        XCTAssertTrue(placed.allSatisfy { $0.boxY >= 0 })
        let ys = placed.map(\.boxY)
        XCTAssertEqual(ys, ys.sorted())
    }

    func testMockStrengthIsCoherent() async throws {
        let repo = MockGymRepository()
        let today = Day(key: "2026-11-22")!
        let all = try await repo.strength(exerciseId: nil, range: .all, today: today)
        XCTAssertFalse(all.exercises.isEmpty)
        XCTAssertEqual(all.exercises.map(\.sessions), all.exercises.map(\.sessions).sorted(by: >))
        XCTAssertEqual(all.exerciseId, all.exercises.first?.id)
        XCTAssertFalse(all.exercises.contains { $0.name == "Dominadas" })
        XCTAssertEqual(all.curve.map(\.date), all.curve.map(\.date).sorted())
        XCTAssertEqual(all.curve.count, Set(all.curve.map(\.date)).count)
        XCTAssertEqual(all.bestE1rm, all.curve.map(\.e1rm).max() ?? 0)
        XCTAssertTrue(all.curve.allSatisfy { $0.reps <= 12 && $0.weight > 0 })
        XCTAssertEqual(all.records.map(\.range), all.records.map(\.range).sorted { order($0) < order($1) })

        let invalid = try await repo.strength(exerciseId: "nope", range: .all, today: today)
        XCTAssertEqual(invalid.exerciseId, all.exerciseId)

        let month = try await repo.strength(exerciseId: all.exerciseId, range: .month, today: today)
        XCTAssertEqual(month.exercises, all.exercises)
        XCTAssertLessThan(month.curve.count, all.curve.count)
        XCTAssertTrue(month.curve.allSatisfy { $0.date >= "2026-10-24" })

        let volume = try await repo.muscleVolume(range: .all, today: today)
        XCTAssertEqual(volume.muscles.map(\.sets), volume.muscles.map(\.sets).sorted(by: >))
        XCTAssertEqual(volume.totalSets, volume.muscles.reduce(0) { $0 + $1.sets })
        XCTAssertEqual(volume.muscles.reduce(0) { $0 + $1.percent }, 100, accuracy: 1.0)
        XCTAssertTrue(volume.muscles.contains { $0.muscle == "cat:espalda" })
        XCTAssertTrue(volume.muscles.allSatisfy { $0.muscle.hasPrefix("cat:") || BodyMap.regions[$0.muscle] != nil })
        let none = try await repo.muscleVolume(range: .week, today: Day(key: "2026-11-23")!)
        XCTAssertTrue(none.muscles.isEmpty)
    }

    private func order(_ key: String) -> Int {
        ["1", "2-3", "4-6", "7-10", "11-15", "16+"].firstIndex(of: key) ?? 99
    }

    func testStatLineFormats() {
        let stats = SessionStats([
            GymSession(id: "a", day: "2026-11-01", routineName: nil, exerciseCount: 1, doneSets: 1, totalSets: 1, volume: 8200.4, durationSeconds: 3600 + 125 * 60),
        ])
        let items = StatLineText.summary(stats)
        XCTAssertEqual(items.map(\.value), ["1", "3 h 5 min", "8200"])
        XCTAssertEqual(items.map(\.suffix), ["sesión", nil, "kg"])
        XCTAssertEqual(StatLineText.minutes(45), "45 min")
        XCTAssertEqual(StatLineText.minutes(60), "1 h 0 min")
        let detail = SessionDetail(id: "s", day: "2026-11-08", time: "18:30", routineName: nil, durationSeconds: 3300, exercises: [])
        XCTAssertEqual(StatLineText.session(detail).map(\.value), ["08/11/2026", "18:30", "55 min", "0 kg"])
        XCTAssertEqual(StatLineText.exercise(weighted: true, bestWeight: 82.5, bestReps: 6, bestE1rm: 99.04, sessions: 9).map(\.value), ["82,5 kg × 6", "99 kg"])
        XCTAssertEqual(StatLineText.exercise(weighted: false, bestWeight: 0, bestReps: 12, bestE1rm: 0, sessions: 9).map(\.label), ["Más reps", "Sesiones"])
        XCTAssertEqual(StatLineText.routine(volumes: [1000, 2000, 4000]).map(\.value), ["4000 kg", "2333 kg"])
        XCTAssertEqual(StatLineText.routine(volumes: []).map(\.value), ["0 kg", "0 kg"])
    }

    func testProgressTabsKeepWebOrderAndMapToSections() {
        XCTAssertEqual(ProgressTab.allCases.map(\.label), ["Rutinas", "Músculos", "Ejercicios", "Fuerza"])
        XCTAssertEqual(ProgressTab.allCases.map(\.section), [.routines, .muscles, .exercises, nil])
    }

    func testProgressDetailCarriesStatsFromServerData() async throws {
        let rec = Recorder()
        let c = try await client(rec) { _ in
            json(#"{"id":"e1","name":"Press banca","category":"pecho","equipment":"Barra","days":[{"date":"2026-11-01","weight":80,"reps":5,"e1rm":93.3,"volume":2000}],"best":{"weight":82.5,"reps":6,"e1rm":99},"trend":"up"}"#)
        }
        let detail = try await c.progressDetail(section: .exercises, id: "e1", range: .all, today: Day(key: "2026-11-22")!)
        XCTAssertEqual(detail?.stats.map(\.label), ["Mejor serie", "1RM est."])
        XCTAssertEqual(detail?.stats.map(\.value), ["82,5 kg × 6", "99 kg"])
    }
}
