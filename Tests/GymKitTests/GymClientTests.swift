import XCTest
import FinanceKit
@testable import GymKit

final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [HTTPRequest] = []

    func add(_ r: HTTPRequest) { lock.lock(); items.append(r); lock.unlock() }
    var requests: [HTTPRequest] { lock.lock(); defer { lock.unlock() }; return items }
    var summary: [String] { requests.map { "\($0.method) \($0.url.path)" } }
}

struct FakeTransport: HTTPTransport {
    let recorder: Recorder
    let handler: @Sendable (HTTPRequest) -> HTTPResponse

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        recorder.add(request)
        return handler(request)
    }
}

private func json(_ text: String, status: Int = 200) -> HTTPResponse {
    HTTPResponse(status: status, data: Data(text.utf8))
}

private let loginJSON = #"{"access_token":"tok","expires_at":"2026-12-16T16:15:44.000Z","user":{"id":"u1","email":"a@b.c","name":"Ander"}}"#

final class GymClientTests: XCTestCase {
    private func client(_ recorder: Recorder, _ handler: @escaping @Sendable (HTTPRequest) -> HTTPResponse) -> GymClient {
        GymClient(baseURL: URL(string: "https://example.com/api/mobile")!, transport: FakeTransport(recorder: recorder, handler: handler))
    }

    func testLoginStoresTokenAndSendsBearer() async throws {
        let rec = Recorder()
        let c = client(rec) { r in
            r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json(#"{"calendar":[],"recurring":[],"weekly_volume":[],"streak":2,"records":[]}"#)
        }
        let auth = try await c.login(Credentials(email: "a@b.c", password: "x"))
        XCTAssertEqual(auth.user.name, "Ander")
        let home = try await c.home(today: Day(key: "2026-11-11")!)
        XCTAssertEqual(home.streak, 2)
        XCTAssertEqual(rec.requests.last?.headers["Authorization"], "Bearer tok")
        XCTAssertEqual(rec.requests.last?.url.path, "/api/mobile/home")
    }

    func testRequestsWithoutLoginAreUnauthorized() async {
        let c = client(Recorder()) { _ in json("{}") }
        do {
            _ = try await c.routines()
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? FinanceError, .unauthorized(""))
        }
    }

    func testReauthenticatesOnceOn401() async throws {
        let rec = Recorder()
        let hits = Counter()
        let c = client(rec) { r in
            if r.url.path.hasSuffix("/auth/login") { return json(loginJSON) }
            return hits.next() == 1 ? json(#"{"error":"No autorizado"}"#, status: 401) : json("[]")
        }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let routines = try await c.routines()
        XCTAssertTrue(routines.isEmpty)
        XCTAssertEqual(rec.summary.filter { $0.hasSuffix("/auth/login") }.count, 2)
    }

    func testDecodesRoutinesAndSessionMapping() async throws {
        let rec = Recorder()
        let c = client(rec) { r in
            switch r.url.path {
            case "/api/mobile/auth/login": return json(loginJSON)
            case "/api/mobile/routines":
                return json(#"[{"id":"r1","name":"Empuje","weekdays":[0,3],"exercises":[{"id":"l1","exercise":{"id":"e1","name":"Press banca","category":"pecho","equipment":"barra"},"sets":4,"reps":8,"rest_seconds":120,"last_weight_kg":80}]}]"#)
            case "/api/mobile/sessions":
                return json(#"[{"id":"s1","started_at":"2026-11-08T23:30:00.000Z","finished_at":null,"duration_seconds":3300,"routine_name":"Empuje","volume":8200.5,"exercise_count":4,"set_count":14,"done_count":13}]"#)
            case "/api/mobile/sessions/s1":
                return json(#"{"id":"s1","started_at":"2026-11-08T11:33:00.000Z","duration_seconds":3300,"routine_id":"r1","exercises":[{"id":"x1","exercise_id":"e1","rest_seconds":90,"exercise":{"id":"e1","name":"Press banca","category":"pecho","equipment":"barra"},"sets":[{"id":"a","set_number":2,"weight_kg":"82.50","reps":6,"completed":true,"is_record":true},{"id":"b","set_number":1,"weight_kg":"80.00","reps":8,"completed":true,"is_record":false}]}]}"#)
            default: return json("{}", status: 404)
            }
        }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let routines = try await c.routines()
        XCTAssertEqual(routines[0].exercises[0].lastWeightKg, 80)
        XCTAssertEqual(routines[0].exercises[0].restSeconds, 120)
        let today = Day(key: "2026-11-11")!
        let sessions = try await c.sessions(today: today)
        XCTAssertEqual(sessions[0].day, "2026-11-09")
        XCTAssertEqual(sessions[0].volume, 8200.5)
        let detail = try await c.sessionDetail(id: "s1", today: today)
        XCTAssertEqual(detail?.routineName, "Empuje")
        XCTAssertEqual(detail?.exercises[0].sets.map(\.number), [1, 2])
        XCTAssertEqual(detail?.exercises[0].sets[1].weightKg, 82.5)
        XCTAssertEqual(detail?.exercises[0].sets[1].isRecord, true)
        XCTAssertEqual(detail?.volume, Int((80.0 * 8 + 82.5 * 6).rounded()))
        XCTAssertEqual(detail?.time, "12:33")
        let missing = try await c.sessionDetail(id: "zz", today: today)
        XCTAssertNil(missing)
    }

    func testProgressMappingAndRangeQuery() async throws {
        let rec = Recorder()
        let c = client(rec) { r in
            switch r.url.path {
            case "/api/mobile/auth/login": return json(loginJSON)
            case "/api/mobile/progress":
                return json(#"{"exercises":[{"id":"e1","name":"Press banca","category":"pecho","equipment":"barra","days":[{"date":"2026-11-01","weight":80,"reps":8,"e1rm":101.3,"volume":640},{"date":"2026-11-08","weight":82.5,"reps":6,"e1rm":99,"volume":495}],"best":{"weight":80,"reps":8,"e1rm":101.3},"trend":"down"}],"routines":[{"id":"r1","name":"Empuje","sessions":[{"id":"s","date":"2026-11-08","volume":10640,"sets":14,"duration_seconds":3000,"by_exercise":{}}],"exercises":[],"total_volume":10640,"trend":"up"},{"id":"r2","name":"Vacía","sessions":[],"exercises":[],"total_volume":0,"trend":null}],"muscles":[{"category":"pecho","exercises":[],"volume":18450,"weekly":[{"date":"2026-11-02","value":9000}],"trend":"flat"}],"week_sessions":1,"week_volume":10,"streak_weeks":1}"#)
            case "/api/mobile/progress/muscles/pecho":
                return json(#"{"category":"pecho","exercises":[],"volume":18450,"weekly":[{"date":"2026-11-02","value":9000},{"date":"2026-11-09","value":9450}],"trend":"up"}"#)
            default: return json("{}", status: 404)
            }
        }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let today = Day(key: "2026-11-11")!
        let data = try await c.progress(range: .week, today: today)
        XCTAssertEqual(rec.requests.last?.url.query, "from=2026-11-09")
        XCTAssertEqual(data.routines.count, 1)
        XCTAssertEqual(data.routines[0].value, "10.640 kg")
        XCTAssertEqual(data.exercises[0].value, "80 kg × 8")
        XCTAssertEqual(data.exercises[0].trend, .down)
        XCTAssertEqual(data.muscles[0].title, "Pecho")
        _ = try await c.progress(range: .all, today: today)
        XCTAssertNil(rec.requests.last?.url.query)
        let detail = try await c.progressDetail(section: .muscles, id: "pecho", range: .all, today: today)
        XCTAssertEqual(detail?.points.count, 2)
        XCTAssertEqual(detail?.changePercent, 5)
    }

    func testSaveRoutineSendsOnlyTheDifferences() async throws {
        let rec = Recorder()
        let state = Counter()
        let before = #"[{"id":"r1","name":"Empuje","weekdays":[0],"exercises":[{"id":"l1","exercise":{"id":"e1","name":"Press","category":"pecho","equipment":"barra"},"sets":4,"reps":8,"rest_seconds":120,"last_weight_kg":null},{"id":"l2","exercise":{"id":"e2","name":"Fondos","category":"tríceps","equipment":"peso"},"sets":3,"reps":12,"rest_seconds":90,"last_weight_kg":null}]}]"#
        let after = #"[{"id":"r1","name":"Empuje B","weekdays":[0,3],"exercises":[{"id":"l1","exercise":{"id":"e1","name":"Press","category":"pecho","equipment":"barra"},"sets":5,"reps":8,"rest_seconds":120,"last_weight_kg":null},{"id":"n1","exercise":{"id":"e3","name":"Curl","category":"bíceps","equipment":"barra"},"sets":3,"reps":10,"rest_seconds":90,"last_weight_kg":null}]}]"#
        let c = client(rec) { r in
            if r.url.path.hasSuffix("/auth/login") { return json(loginJSON) }
            if r.method == "GET" { return json(state.next() == 1 ? before : after) }
            return json("{}")
        }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let edited = Routine(id: "r1", name: "Empuje B", weekdays: [0, 3], exercises: [
            RoutineExercise(id: "l1", exercise: GymExercise(id: "e1", name: "Press", category: "pecho", equipment: "barra"), sets: 5, reps: 8, restSeconds: 120),
            RoutineExercise(id: "local", exercise: GymExercise(id: "e3", name: "Curl", category: "bíceps", equipment: "barra"), sets: 3, reps: 10, restSeconds: 90),
        ])
        let saved = try await c.saveRoutine(edited)
        XCTAssertEqual(saved.exercises.map(\.id), ["l1", "n1"])
        let writes = rec.summary.filter { !$0.hasPrefix("GET") && !$0.hasSuffix("/auth/login") }
        XCTAssertEqual(writes, [
            "PUT /api/mobile/routines/r1",
            "DELETE /api/mobile/routines/r1/exercises/l2",
            "PUT /api/mobile/routines/r1/exercises/l1",
            "POST /api/mobile/routines/r1/exercises",
        ])
    }

    func testCheckUsesMondayOfCurrentWeek() async throws {
        let rec = Recorder()
        let c = client(rec) { r in r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json(#"{"ok":true}"#) }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        try await c.setCheck(routineId: "r1", weekday: 2, status: .skipped)
        let body = try JSONSerialization.jsonObject(with: rec.requests.last!.body!) as! [String: Any]
        XCTAssertEqual(body["status"] as? String, "skipped")
        XCTAssertEqual(body["weekday"] as? Int, 2)
        XCTAssertEqual(body["week_start"] as? String, WeekStrip.monday(of: Day.today()).key)
        try await c.setCheck(routineId: "r1", weekday: 2, status: nil)
        let cleared = try JSONSerialization.jsonObject(with: rec.requests.last!.body!) as! [String: Any]
        XCTAssertTrue(cleared["status"] is NSNull)
    }

    func testLiveSessionStartAndSync() async throws {
        let rec = Recorder()
        let c = client(rec) { r in
            switch (r.method, r.url.path) {
            case (_, "/api/mobile/auth/login"): return json(loginJSON)
            case ("POST", "/api/mobile/sessions"): return json(#"{"id":"s9"}"#)
            case ("GET", "/api/mobile/sessions/s9"):
                return json(#"{"id":"s9","started_at":"2026-11-16T10:00:00.000Z","routine_id":"r1","duration_seconds":null,"exercises":[{"id":"x1","exercise_id":"e1","rest_seconds":120,"exercise":{"id":"e1","name":"Press banca","category":"pecho","equipment":"barra"},"sets":[{"id":"a","set_number":1,"weight_kg":"80.00","reps":8,"completed":false,"is_record":false}]}]}"#)
            case ("GET", "/api/mobile/sessions/s9/bests"): return json(#"{"x1":{"w":82.5,"e":104}}"#)
            case ("GET", "/api/mobile/routines"): return json(#"[{"id":"r1","name":"Empuje","weekdays":[],"exercises":[]}]"#)
            case ("GET", "/api/mobile/sessions/active"): return json(#"{"id":"s9","started_at":"2026-11-16T10:00:00.000Z","routine_name":"Empuje","paused_at_ms":null,"paused_ms":0}"#)
            default: return json(#"{"ok":true}"#)
            }
        }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let snapshot = try await c.startSession(routineId: "r1")
        XCTAssertEqual(snapshot.sessionId, "s9")
        XCTAssertEqual(snapshot.session.routineName, "Empuje")
        XCTAssertEqual(snapshot.session.exercises[0].restSeconds, 120)
        XCTAssertEqual(snapshot.session.exercises[0].bestKg, 82.5)
        XCTAssertEqual(snapshot.session.exercises[0].sets[0].weightKg, 80)
        XCTAssertEqual(snapshot.session.exercises[0].previous, "Mejor · 82.5 kg")
        let active = try await c.activeSession()
        XCTAssertEqual(active?.id, "s9")
        try await c.saveSet(setId: "a", weightKg: 82.5, reps: 8, completed: true)
        let body = try JSONSerialization.jsonObject(with: rec.requests.last!.body!) as! [String: Any]
        XCTAssertEqual(body["completed"] as? Bool, true)
        XCTAssertEqual(rec.summary.last, "PUT /api/mobile/session-sets/a")
        try await c.finishSession(id: "s9", durationSeconds: 3000)
        XCTAssertEqual(rec.summary.last, "POST /api/mobile/sessions/s9/finish")
    }

    func testNoActiveSession() async throws {
        let c = client(Recorder()) { r in r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json(#"{"id":null}"#) }
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let active = try await c.activeSession()
        XCTAssertNil(active)
    }

    func testBypassHeaderIsSentOnLoginAndRequests() async throws {
        let rec = Recorder()
        let c = GymClient(
            baseURL: URL(string: "https://example.com/api/mobile")!,
            transport: FakeTransport(recorder: rec) { r in r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json("[]") },
            bypassSecret: " secreto "
        )
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        _ = try await c.routines()
        XCTAssertEqual(rec.requests.map { $0.headers["x-vercel-protection-bypass"] }, ["secreto", "secreto"])
        let plain = client(Recorder()) { r in r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json("[]") }
        _ = try await plain.login(Credentials(email: "a@b.c", password: "x"))
    }

    func testClearErrorsForProtectedAndMissingServer() async throws {
        let protected = client(Recorder()) { _ in json(#"{"protection":{"vercel_auth_enabled":true}}"#, status: 401) }
        do {
            _ = try await protected.login(Credentials(email: "a@b.c", password: "x"))
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual((error as? FinanceError)?.errorDescription, "El servidor está protegido por Vercel: revisa el secreto de bypass.")
        }
        let missing = client(Recorder()) { _ in HTTPResponse(status: 404, data: Data("<html>not found</html>".utf8)) }
        do {
            _ = try await missing.login(Credentials(email: "a@b.c", password: "x"))
            XCTFail("debería fallar")
        } catch {
            XCTAssertTrue((error as? FinanceError)?.errorDescription?.contains("/api/mobile") == true)
        }
        let wrong = client(Recorder()) { _ in json(#"{"error":"Credenciales no válidas"}"#, status: 401) }
        do {
            _ = try await wrong.login(Credentials(email: "a@b.c", password: "x"))
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual((error as? FinanceError)?.errorDescription, "Credenciales no válidas")
        }
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func next() -> Int { lock.lock(); defer { lock.unlock() }; value += 1; return value }
}
