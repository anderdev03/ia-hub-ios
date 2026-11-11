#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var snapshot: HomeSnapshot?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private struct Entry {
        let data: HomeRangeData
        let at: Date
    }

    private let client: FinanceClient
    private let onUnauthorized: () -> Void
    private var base: HomeStatic?
    private var baseAt: Date?
    private var cache: [HomeRange: Entry] = [:]
    private var revision = -1

    private let baseLifetime: TimeInterval = 180
    private let rangeLifetime: TimeInterval = 120

    init(client: FinanceClient, onUnauthorized: @escaping () -> Void) {
        self.client = client
        self.onUnauthorized = onUnauthorized
    }

    func load(range: HomeRange, revision: Int, force: Bool = false) async {
        let changed = revision != self.revision || force
        if changed { cache.removeAll() }

        if let base, let entry = cache[range] {
            snapshot = HomeSnapshot(base: base, data: entry.data)
        }

        let needBase = changed || base == nil || isOld(baseAt, baseLifetime)
        let needRange = cache[range] == nil || isOld(cache[range]?.at, rangeLifetime)
        if !needBase && !needRange { return }

        isLoading = true
        defer { isLoading = false }
        do {
            let today = base?.today ?? Day.today()
            async let freshBase = fetchBase(needBase)
            async let freshRange = fetchRange(needRange, range: range, today: today)
            let newBase = try await freshBase
            let newRange = try await freshRange
            if Task.isCancelled { return }
            if let newBase {
                base = newBase
                baseAt = Date()
            }
            if let newRange { cache[range] = Entry(data: newRange, at: Date()) }
            self.revision = revision
            if let base, let entry = cache[range] {
                snapshot = HomeSnapshot(base: base, data: entry.data)
            }
            errorMessage = nil
        } catch let error as FinanceError {
            if Task.isCancelled { return }
            if case .unauthorized = error { onUnauthorized() }
            errorMessage = error.errorDescription
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudieron cargar los datos."
        }
    }

    private func fetchBase(_ needed: Bool) async throws -> HomeStatic? {
        guard needed else { return nil }
        return try await client.loadHomeStatic()
    }

    private func fetchRange(_ needed: Bool, range: HomeRange, today: Day) async throws -> HomeRangeData? {
        guard needed else { return nil }
        return try await client.loadHomeRange(range, today: today)
    }

    private func isOld(_ date: Date?, _ lifetime: TimeInterval) -> Bool {
        guard let date else { return true }
        return Date().timeIntervalSince(date) > lifetime
    }
}
#endif
