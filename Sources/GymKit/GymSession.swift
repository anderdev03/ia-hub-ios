import Foundation
import FinanceKit

public enum GymSessionValidation: Equatable, Sendable {
    case valid(GymAuth)
    case rejected
    case offline

    public init(stored: GymAuth, result: Result<GymAuth, Error>) {
        switch result {
        case .success(let fresh):
            self = fresh.user.id == stored.user.id ? .valid(fresh) : .rejected
        case .failure(let error):
            if case .unauthorized = error as? FinanceError {
                self = .rejected
            } else {
                self = .offline
            }
        }
    }
}

public enum GymSessionMigration {
    public static let legacyServerKeys = ["gym.apiBase", "gym.bypass"]

    public static func requiresReset(_ value: (String) -> Any?) -> Bool {
        legacyServerKeys.contains { value($0) != nil }
    }
}
