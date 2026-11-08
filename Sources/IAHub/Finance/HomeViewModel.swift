#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var range: HomeRange = .month
    @Published private(set) var snapshot: HomeSnapshot?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let client: FinanceClient
    private let onUnauthorized: () -> Void

    init(client: FinanceClient, onUnauthorized: @escaping () -> Void) {
        self.client = client
        self.onUnauthorized = onUnauthorized
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await client.loadHome(range: range)
            if Task.isCancelled { return }
            snapshot = result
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
}
#endif
