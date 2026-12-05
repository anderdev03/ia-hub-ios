import Foundation
import FinanceKit

public actor GymClient: GymRepository {
    public static let production = URL(string: "https://ia-hub-gym.vercel.app/api/mobile")!

    private let baseURL: URL
    private let transport: HTTPTransport
    private var token: String?
    private var credentials: Credentials?
    private var authObserver: (@Sendable (GymAuth) -> Void)?
    private var unauthorizedObserver: (@Sendable () -> Void)?
    private var relogin: Task<GymAuth, Error>?
    private var routineNames: [String: String] = [:]
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    public init(baseURL: URL = GymClient.production, transport: HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    public var isAuthenticated: Bool { token != nil }

    public func setAuthObserver(_ observer: @escaping @Sendable (GymAuth) -> Void) {
        authObserver = observer
    }

    public func setUnauthorizedObserver(_ observer: @escaping @Sendable () -> Void) {
        unauthorizedObserver = observer
    }

    public func validate(_ stored: GymAuth, credentials: Credentials) async -> GymSessionValidation {
        let result: Result<GymAuth, Error>
        do {
            result = .success(try await login(credentials))
        } catch {
            result = .failure(error)
        }
        let validation = GymSessionValidation(stored: stored, result: result)
        if case .rejected = validation { logout() }
        return validation
    }

    public func restore(accessToken: String, credentials: Credentials) {
        token = accessToken
        self.credentials = credentials
    }

    public func login(_ creds: Credentials) async throws -> GymAuth {
        let body = try JSONSerialization.data(withJSONObject: ["email": creds.email, "password": creds.password])
        let response = try await transport.send(
            HTTPRequest(
                method: "POST",
                url: url("/auth/login"),
                headers: ["Content-Type": "application/json", "Accept": "application/json"],
                body: body
            )
        )
        try check(response)
        let auth: GymAuth = try decode(response.data)
        token = auth.accessToken
        credentials = creds
        authObserver?(auth)
        return auth
    }

    public func logout() {
        token = nil
        credentials = nil
        routineNames = [:]
    }

    public func home(today: Day) async throws -> GymHome {
        try await get("/home")
    }

    public func activity(year: Int) async throws -> GymActivityYear {
        try await get("/activity", query: [URLQueryItem(name: "year", value: String(year))])
    }

    public func routines() async throws -> [Routine] {
        try await get("/routines")
    }

    public func readsMeta(since: String?) async throws -> ReadsMetaPage {
        let query = since.map { [URLQueryItem(name: "since", value: $0)] } ?? []
        return try await get("/reads/meta", query: query)
    }

    public func putReadsMeta(document: String, rating: ReadsField<Int>, startedAt: ReadsField<String>, finishedAt: ReadsField<String>, editedAt: Date) async throws -> ReadsMetaPut {
        var body: [String: Any] = ["edited_at": ReadsMetaDates.string(editedAt)]
        if let value = rating.jsonValue { body["rating"] = value }
        if let value = startedAt.jsonValue { body["started_at"] = value }
        if let value = finishedAt.jsonValue { body["finished_at"] = value }
        return try await send("PUT", "/reads/meta/\(document)", body: body)
    }

    public func readsCovers() async throws -> ReadsCoverList {
        try await get("/reads/covers")
    }

    public func readsCover(document: String) async throws -> ReadsCoverFile {
        try await get("/reads/covers/\(document)")
    }

    public func putReadsCover(document: String, base64: String) async throws {
        try await sendVoid("PUT", "/reads/covers/\(document)", body: ["data": base64])
    }

    public func readsLibrary() async throws -> ReadsLibraryPage {
        try await get("/reads/library")
    }

    public func putReadsLibrary(kind: String, key: String, data: [String: Any]?, editedAt: Date) async throws -> ReadsLibraryPut {
        let body: [String: Any] = ["data": data ?? NSNull(), "edited_at": ReadsMetaDates.string(editedAt)]
        return try await send("PUT", "/reads/library/\(kind)/\(key)", body: body)
    }

    public func setCheck(routineId: String, weekday: Int, status: RecurringStatus?) async throws {
        let weekStart = WeekStrip.monday(of: Day.today()).key
        var body: [String: Any] = ["routine_id": routineId, "week_start": weekStart, "weekday": weekday]
        body["status"] = status?.rawValue ?? NSNull()
        try await sendVoid("PUT", "/checks", body: body)
    }

    @discardableResult
    public func saveRoutine(_ routine: Routine) async throws -> Routine {
        let existing = try await routines()
        guard let server = existing.first(where: { $0.id == routine.id }) else {
            let created: IDResponse = try await send("POST", "/routines", body: ["name": routine.name, "weekdays": routine.weekdays])
            for line in routine.exercises {
                try await addLine(created.id, line)
            }
            return try await reload(created.id)
        }
        if server.name != routine.name || server.weekdays != routine.weekdays {
            try await sendVoid("PUT", "/routines/\(routine.id)", body: ["name": routine.name, "weekdays": routine.weekdays])
        }
        let kept = Set(routine.exercises.map(\.id))
        for line in server.exercises where !kept.contains(line.id) {
            try await sendVoid("DELETE", "/routines/\(routine.id)/exercises/\(line.id)")
        }
        let serverIds = Set(server.exercises.map(\.id))
        let serverLines = Dictionary(uniqueKeysWithValues: server.exercises.map { ($0.id, $0) })
        for line in routine.exercises where serverIds.contains(line.id) {
            if let old = serverLines[line.id], old.sets != line.sets || old.reps != line.reps || old.restSeconds != line.restSeconds {
                try await sendVoid(
                    "PUT",
                    "/routines/\(routine.id)/exercises/\(line.id)",
                    body: ["sets": line.sets, "reps": line.reps, "rest_seconds": line.restSeconds]
                )
            }
        }
        var added = false
        for line in routine.exercises where !serverIds.contains(line.id) {
            try await addLine(routine.id, line)
            added = true
        }
        var result = try await reload(routine.id)
        let desired = Self.desiredOrder(local: routine.exercises, serverBefore: serverIds, result: result.exercises)
        if added || desired != result.exercises.map(\.id) {
            if desired != result.exercises.map(\.id) {
                try await sendVoid("PUT", "/routines/\(routine.id)/order", body: ["ids": desired])
                result = try await reload(routine.id)
            }
        }
        return result
    }

    static func desiredOrder(local: [RoutineExercise], serverBefore: Set<String>, result: [RoutineExercise]) -> [String] {
        var fresh = result.filter { !serverBefore.contains($0.id) }
        var order: [String] = []
        for line in local {
            if serverBefore.contains(line.id) {
                order.append(line.id)
            } else if let i = fresh.firstIndex(where: { $0.exercise.id == line.exercise.id }) {
                order.append(fresh.remove(at: i).id)
            }
        }
        return order
    }

    public func deleteRoutine(id: String) async throws {
        try await sendVoid("DELETE", "/routines/\(id)")
    }

    public func sessions(today: Day) async throws -> [GymSession] {
        let rows: [SessionRowDTO] = try await get("/sessions")
        for row in rows { routineNames[row.id] = row.routineName }
        return rows.compactMap(GymMapping.session)
    }

    public func sessionDetail(id: String, today: Day) async throws -> SessionDetail? {
        if routineNames[id] == nil { _ = try await sessions(today: today) }
        let dto: SessionFullDTO
        do {
            dto = try await get("/sessions/\(id)")
        } catch FinanceError.http(404, _) {
            return nil
        }
        return GymMapping.detail(dto, routineName: routineNames[id] ?? nil)
    }

    public func progress(range: GymRange, today: Day) async throws -> ProgressData {
        let dto: ProgressDTO = try await get("/progress", query: fromQuery(range, today))
        return ProgressData(
            routines: dto.routines.compactMap(GymMapping.routineRow),
            muscles: dto.muscles.map(GymMapping.muscleRow),
            exercises: dto.exercises.map(GymMapping.exerciseRow)
        )
    }

    public func progressDetail(section: ProgressSection, id: String, range: GymRange, today: Day) async throws -> ProgressDetail? {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        do {
            switch section {
            case .exercises:
                let dto: ExerciseProgressDTO = try await get("/progress/exercises/\(encoded)", query: fromQuery(range, today))
                return GymMapping.exerciseDetail(dto)
            case .routines:
                let dto: RoutineProgressDTO = try await get("/progress/routines/\(encoded)", query: fromQuery(range, today))
                return GymMapping.routineDetail(dto)
            case .muscles:
                let dto: MuscleProgressDTO = try await get("/progress/muscles/\(encoded)", query: fromQuery(range, today))
                return GymMapping.muscleDetail(dto)
            }
        } catch FinanceError.http(404, _) {
            return nil
        }
    }

    public func strength(exerciseId: String?, range: GymRange, today: Day) async throws -> StrengthData {
        var query = fromQuery(range, today)
        if let exerciseId, !exerciseId.isEmpty { query.insert(URLQueryItem(name: "exercise_id", value: exerciseId), at: 0) }
        return try await get("/progress/strength", query: query)
    }

    public func muscleVolume(range: GymRange, today: Day) async throws -> MuscleVolumeData {
        try await get("/progress/muscle-volume", query: fromQuery(range, today))
    }

    public func monthlyReport(month: String?) async throws -> GymMonthlyReport {
        var query: [URLQueryItem] = []
        if let month, !month.isEmpty { query.append(URLQueryItem(name: "month", value: month)) }
        return try await get("/progress/report", query: query)
    }

    public func catalog() async throws -> [CatalogExercise] {
        let rows: [CatalogDTO] = try await get("/exercises")
        return rows.map(GymMapping.catalogItem)
    }

    public func startSession(routineId: String?) async throws -> LiveSnapshot {
        var body: [String: Any] = [:]
        body["routine_id"] = routineId ?? NSNull()
        let created: IDResponse = try await send("POST", "/sessions", body: body)
        return try await liveSnapshot(sessionId: created.id)
    }

    public func liveSnapshot(sessionId: String) async throws -> LiveSnapshot {
        async let full: SessionFullDTO = get("/sessions/\(sessionId)")
        async let bests: [String: BestDTO] = get("/sessions/\(sessionId)/bests")
        let dto = try await full
        let best = (try? await bests) ?? [:]
        var name = routineNames[sessionId] ?? nil
        if name == nil, let routineId = dto.routineId {
            name = try? await routines().first { $0.id == routineId }?.name
        }
        return GymMapping.liveSnapshot(dto, routineName: name, bests: best)
    }

    public func activeSession() async throws -> ActiveSession? {
        let dto: ActiveDTO = try await get("/sessions/active")
        guard let id = dto.id, let started = GymTime.date(dto.startedAt) else { return nil }
        return ActiveSession(id: id, startedAt: started, routineName: dto.routineName)
    }

    public func saveSet(setId: String, weightKg: Double, reps: Int, completed: Bool) async throws {
        try await sendVoid("PUT", "/session-sets/\(setId)", body: ["weight_kg": weightKg, "reps": reps, "completed": completed])
    }

    public func addSet(sessionExerciseId: String) async throws {
        try await sendVoid("POST", "/session-exercises/\(sessionExerciseId)/sets")
    }

    public func removeSet(setId: String) async throws {
        try await sendVoid("DELETE", "/session-sets/\(setId)")
    }

    public func addSessionExercise(sessionId: String, exerciseId: String) async throws {
        try await sendVoid("POST", "/sessions/\(sessionId)/exercises", body: ["exercise_id": exerciseId, "sets": 3, "reps": 10, "rest_seconds": 90])
    }

    public func swapSessionExercise(sessionExerciseId: String, exerciseId: String) async throws {
        try await sendVoid("POST", "/session-exercises/\(sessionExerciseId)/swap", body: ["exercise_id": exerciseId])
    }

    public func finishSession(id: String, durationSeconds: Int) async throws {
        try await sendVoid("POST", "/sessions/\(id)/finish", body: ["duration_seconds": durationSeconds])
    }

    public func discardSession(id: String) async throws {
        try await sendVoid("DELETE", "/sessions/\(id)")
    }

    private func fromQuery(_ range: GymRange, _ today: Day) -> [URLQueryItem] {
        guard let from = range.from(today: today) else { return [] }
        return [URLQueryItem(name: "from", value: from.key)]
    }

    private func reload(_ id: String) async throws -> Routine {
        guard let routine = try await routines().first(where: { $0.id == id }) else {
            throw FinanceError.http(404, "Rutina no encontrada")
        }
        return routine
    }

    private func addLine(_ routineId: String, _ line: RoutineExercise) async throws {
        try await sendVoid(
            "POST",
            "/routines/\(routineId)/exercises",
            body: ["exercise_id": line.exercise.id, "sets": line.sets, "reps": line.reps, "rest_seconds": line.restSeconds]
        )
    }

    struct IDResponse: Decodable, Sendable {
        let id: String
    }

    func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: baseURL.appendingPathComponent(String(path.drop(while: { $0 == "/" }))), resolvingAgainstBaseURL: false)
        components?.queryItems = query.isEmpty ? nil : query
        return components?.url ?? baseURL
    }

    private func get<T: Decodable & Sendable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let response = try await perform(method: "GET", path: path, query: query, body: nil)
        return try decode(response.data)
    }

    private func send<T: Decodable & Sendable>(_ method: String, _ path: String, body: [String: Any]) async throws -> T {
        let response = try await perform(method: method, path: path, query: [], body: try JSONSerialization.data(withJSONObject: body))
        return try decode(response.data)
    }

    private func sendVoid(_ method: String, _ path: String, body: [String: Any]? = nil) async throws {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        _ = try await perform(method: method, path: path, query: [], body: data)
    }

    private func perform(method: String, path: String, query: [URLQueryItem], body: Data?) async throws -> HTTPResponse {
        guard token != nil else { throw FinanceError.unauthorized("") }
        do {
            var response = try await transport.send(request(method, path, query, body))
            if response.status == 401, credentials != nil {
                _ = try await reauthenticate()
                response = try await transport.send(request(method, path, query, body))
            }
            try check(response)
            return response
        } catch FinanceError.unauthorized(let message) {
            if token != nil {
                logout()
                unauthorizedObserver?()
            }
            throw FinanceError.unauthorized(message)
        }
    }

    private func request(_ method: String, _ path: String, _ query: [URLQueryItem], _ body: Data?) -> HTTPRequest {
        var headers = ["Accept": "application/json", "Authorization": "Bearer \(token ?? "")"]
        if body != nil { headers["Content-Type"] = "application/json" }
        return HTTPRequest(method: method, url: url(path, query: query), headers: headers, body: body)
    }

    private func reauthenticate() async throws -> GymAuth {
        if let relogin { return try await relogin.value }
        guard let credentials else { throw FinanceError.unauthorized("") }
        let task = Task { try await self.login(credentials) }
        relogin = task
        defer { relogin = nil }
        return try await task.value
    }

    private func check(_ response: HTTPResponse) throws {
        guard !(200..<300).contains(response.status) else { return }
        let object = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any]
        let message = object?["error"] as? String ?? ""
        if response.status == 401 { throw FinanceError.unauthorized(message) }
        if response.status == 404, message.isEmpty {
            throw FinanceError.http(404, "No se encontró la API de Gym.")
        }
        throw FinanceError.http(response.status, message.isEmpty ? "Error \(response.status)" : message)
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw FinanceError.decoding(String(describing: error))
        }
    }
}
