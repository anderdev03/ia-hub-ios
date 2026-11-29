import XCTest
import FinanceKit
@testable import GymKit

private func json(_ text: String, status: Int = 200) -> HTTPResponse {
    HTTPResponse(status: status, data: Data(text.utf8))
}

private final class ReportStore: ResponseStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]

    func load(_ key: String) -> Data? { lock.lock(); defer { lock.unlock() }; return items[key] }
    func save(_ data: Data, for key: String) { lock.lock(); items[key] = data; lock.unlock() }
    func clear() { lock.lock(); items = [:]; lock.unlock() }
}

private struct ReportFlaky: HTTPTransport {
    let behavior: @Sendable (HTTPRequest) throws -> HTTPResponse
    func send(_ request: HTTPRequest) async throws -> HTTPResponse { try behavior(request) }
}

private let reportJSON = #"""
{"month":"2026-10","previous_month":"2026-09","sessions":18,"total_seconds":33600,"volume_kg":84200,"training_days":17,
"previous":{"sessions":10,"total_seconds":30000,"volume_kg":86000,"training_days":9},
"records":[{"exercise_id":"e1","exercise_name":"Press banca","range":"4-6","label":"4-6 reps","weight":105,"reps":5,"e1rm":122.5,"date":"2026-10-10"}],
"muscles":[{"muscle":"chest","label":"Pecho","category":"pecho","sets":42,"volume_kg":18400,"percent":18.4,"previous_sets":36},{"muscle":"cat:core","label":"Core","category":"core","sets":10,"volume_kg":0,"percent":4.4,"previous_sets":0}],
"total_sets":228}
"""#

final class ReportTests: XCTestCase {
    private func client(_ recorder: Recorder, transport: HTTPTransport? = nil, _ handler: @escaping @Sendable (HTTPRequest) -> HTTPResponse = { _ in json(reportJSON) }) async -> GymClient {
        let c = GymClient(baseURL: URL(string: "https://example.com/api/mobile")!, transport: transport ?? FakeTransport(recorder: recorder, handler: handler))
        await c.restore(accessToken: "tok", credentials: Credentials(email: "a@b.c", password: "x"))
        return c
    }

    func testDecodesReportAndSendsMonth() async throws {
        let rec = Recorder()
        let c = await client(rec)
        let report = try await c.monthlyReport(month: "2026-10")
        XCTAssertEqual(report.sessions, 18)
        XCTAssertEqual(report.previous.trainingDays, 9)
        XCTAssertEqual(report.records.first?.exerciseName, "Press banca")
        XCTAssertEqual(report.records.first?.subtitle, "4-6 reps · 10 oct")
        XCTAssertEqual(report.muscles.last?.previousSets, 0)
        XCTAssertEqual(report.totalSets, 228)
        let request = try XCTUnwrap(rec.requests.last)
        XCTAssertEqual(request.url.path, "/api/mobile/progress/report")
        XCTAssertEqual(request.url.query, "month=2026-10")
    }

    func testCurrentMonthOmitsQuery() async throws {
        let rec = Recorder()
        let c = await client(rec)
        _ = try await c.monthlyReport(month: nil)
        XCTAssertNil(rec.requests.last?.url.query)
    }

    func testInvalidMonthSurfacesServerError() async {
        let rec = Recorder()
        let c = await client(rec) { _ in json(#"{"error":"Mes no válido"}"#, status: 400) }
        do {
            _ = try await c.monthlyReport(month: "2099-01")
            XCTFail("debía fallar")
        } catch FinanceError.http(let status, let message) {
            XCTAssertEqual(status, 400)
            XCTAssertEqual(message, "Mes no válido")
        } catch {
            XCTFail("\(error)")
        }
    }

    func testSeenReportServedOffline() async throws {
        let store = ReportStore()
        let rec = Recorder()
        let online = await client(rec, transport: OfflineFallbackTransport(inner: ReportFlaky { _ in json(reportJSON) }, store: store))
        let first = try await online.monthlyReport(month: "2026-10")
        let offline = await client(rec, transport: OfflineFallbackTransport(inner: ReportFlaky { _ in throw URLError(.notConnectedToInternet) }, store: store))
        let again = try await offline.monthlyReport(month: "2026-10")
        XCTAssertEqual(first, again)
        do {
            _ = try await offline.monthlyReport(month: "2026-09")
            XCTFail("un mes no visto no está en caché")
        } catch {
            XCTAssertTrue(error is URLError)
        }
    }

    func testDeltaIsHiddenWithoutPreviousAndKeepsSign() {
        XCTAssertNil(ReportDelta.pct(current: 5, previous: 0))
        XCTAssertNil(ReportDelta.pct(current: 10, previous: 10))
        XCTAssertEqual(ReportDelta.pct(current: 12, previous: 10), 20)
        XCTAssertEqual(ReportDelta.pct(current: 2, previous: 6), -67)
        XCTAssertEqual(ReportDelta.label(20), "+20%")
        XCTAssertEqual(ReportDelta.label(-67), "-67%")
    }

    func testCurrentMonthComparesAgainstPreviousPace() {
        let report = GymMonthlyReport(
            month: "2026-11", previousMonth: "2026-10", sessions: 6, totalSeconds: 21_600, volumeKg: 30_000, trainingDays: 6,
            previous: GymMonthTotals(sessions: 18, totalSeconds: 64_800, volumeKg: 90_000, trainingDays: 17),
            records: [], muscles: [ReportMuscle(muscle: "chest", label: "Pecho", category: "pecho", sets: 10, volumeKg: 0, percent: 50, previousSets: 30)],
            totalSets: 20
        )
        let midMonth = Day(key: "2026-11-15")!
        XCTAssertEqual(report.deltaScale(today: midMonth), 0.5)
        XCTAssertEqual(report.stats(today: midMonth).map(\ReportStat.delta), [-33, -33, -33])
        XCTAssertEqual(report.muscles[0].delta(scale: report.deltaScale(today: midMonth)), -33)
        XCTAssertEqual(report.deltaNote(today: midMonth), "% frente al ritmo del mes anterior")
        let early = Day(key: "2026-11-06")!
        XCTAssertNil(report.deltaScale(today: early))
        XCTAssertEqual(report.stats(today: early).map(\ReportStat.delta), [nil, nil, nil])
        XCTAssertNil(report.deltaNote(today: early))
        let lastDay = Day(key: "2026-11-30")!
        XCTAssertEqual(report.deltaScale(today: lastDay), 1)
        XCTAssertEqual(report.stats(today: lastDay).map(\ReportStat.delta), [-67, -67, -67])
        XCTAssertEqual(ReportDelta.scale(month: "2026-10", today: early), 1)
    }

    func testStatsAndTexts() throws {
        let report = try JSONDecoder.snake.decode(GymMonthlyReport.self, from: Data(reportJSON.utf8))
        let stats = report.stats(today: Day(key: "2026-11-22")!)
        XCTAssertEqual(stats.map(\ReportStat.value), ["18", "9 h 20 min", "84.200"])
        XCTAssertEqual(stats.map(\ReportStat.suffix), ["ses.", nil, "kg"])
        XCTAssertEqual(stats.map(\ReportStat.delta), [80, 12, -2])
        XCTAssertEqual(report.daysText, "17 días entrenados · 9 el mes anterior")
        XCTAssertEqual(report.muscles[0].summary, "42 series · 18.400 kg · 18,4 %")
        XCTAssertEqual(report.muscles[0].delta(scale: 1), 17)
        XCTAssertNil(report.muscles[1].delta(scale: 1))
        XCTAssertNil(report.deltaNote(today: Day(key: "2026-11-22")!))
        XCTAssertEqual(report.barFraction(report.muscles[1]), 10.0 / 42.0, accuracy: 1e-9)
        XCTAssertFalse(report.isEmpty)
    }

    func testPreviewLimits() {
        let record = ReportRecord(exerciseId: "e", exerciseName: "X", range: "1", label: "1 rep", weight: 100, reps: 1, e1rm: 103, date: "2026-10-01")
        let records = (0..<11).map { ReportRecord(exerciseId: "e\($0)", exerciseName: "X", range: record.range, label: record.label, weight: 100, reps: 1, e1rm: 103, date: record.date) }
        let muscles = (0..<9).map { ReportMuscle(muscle: "m\($0)", label: "M", category: "c", sets: 9 - $0, volumeKg: 0, percent: 0, previousSets: 0) }
        let report = GymMonthlyReport(month: "2026-10", previousMonth: "2026-09", sessions: 1, totalSeconds: 60, volumeKg: 0, trainingDays: 1, previous: .zero, records: records, muscles: muscles, totalSets: 45)
        XCTAssertEqual(report.visibleRecords(all: false).count, 8)
        XCTAssertEqual(report.visibleRecords(all: true).count, 11)
        XCTAssertEqual(report.hiddenRecords, 3)
        XCTAssertEqual(report.topMuscles.count, 6)
        XCTAssertEqual(report.daysText, "1 día entrenado · 0 el mes anterior")
    }

    func testFormatting() {
        XCTAssertEqual(ReportFormat.hm(2_700), "45 min")
        XCTAssertEqual(ReportFormat.hm(3_600), "1 h 0 min")
        XCTAssertEqual(ReportFormat.hm(0), "0 min")
    }

    func testMonthNavigation() {
        let today = Day(key: "2026-11-22")!
        XCTAssertEqual(ReportMonth.current(today: today), "2026-11")
        XCTAssertEqual(ReportMonth.shift("2026-01", by: -1), "2025-12")
        XCTAssertEqual(ReportMonth.shift("2025-12", by: 1), "2026-01")
        XCTAssertEqual(ReportMonth.shift("2026-11", by: -11), "2025-12")
        XCTAssertTrue(ReportMonth.canGoForward("2026-10", today: today))
        XCTAssertFalse(ReportMonth.canGoForward("2026-11", today: today))
        XCTAssertEqual(ReportMonth.label("2026-10"), "Octubre 2026")
        XCTAssertTrue(ReportMonth.isValid("2026-02"))
        XCTAssertFalse(ReportMonth.isValid("2026-13"))
        XCTAssertFalse(ReportMonth.isValid("2026-1"))
    }

    func testMockIsCoherent() async throws {
        let repo = MockGymRepository()
        let today = Day.today()
        let current = try await repo.monthlyReport(month: nil)
        XCTAssertEqual(current.month, today.monthKey)
        XCTAssertEqual(current.previousMonth, ReportMonth.shift(today.monthKey, by: -1))
        XCTAssertEqual(current.totalSets, current.muscles.reduce(0) { $0 + $1.sets })
        let past = try await repo.monthlyReport(month: ReportMonth.shift(today.monthKey, by: -3))
        XCTAssertEqual(past.trainingDays, past.sessions)
        let empty = try await repo.monthlyReport(month: "2001-01")
        XCTAssertTrue(empty.isEmpty)
        XCTAssertTrue(empty.records.isEmpty)
        XCTAssertTrue(empty.muscles.isEmpty)
        do {
            _ = try await repo.monthlyReport(month: ReportMonth.shift(today.monthKey, by: 1))
            XCTFail("mes futuro")
        } catch FinanceError.http(let status, _) {
            XCTAssertEqual(status, 400)
        }
    }
}

private extension JSONDecoder {
    static var snake: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}
