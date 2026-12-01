#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import LocalAuthentication

@MainActor
final class AppLock: ObservableObject {
    @Published private(set) var locked: Bool
    @Published private(set) var shielded = false

    private static var lastSeen: Date?
    private static let grace: TimeInterval = 20

    private var leftAt: Date?
    private var busy = false

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "finance.faceid") as? Bool ?? true
    }

    static func touch() {
        lastSeen = Date()
    }

    init() {
        let recent = Self.lastSeen.map { Date().timeIntervalSince($0) < Self.grace } ?? false
        locked = Self.enabled && !recent
    }

    func authenticate() async {
        guard Self.enabled else {
            locked = false
            return
        }
        guard locked, !busy else { return }
        busy = true
        defer { busy = false }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            locked = false
            return
        }
        let granted = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Desbloquea Finance")) ?? false
        if granted {
            Self.touch()
            Haptics.success()
            withAnimation(.easeInOut(duration: 0.25)) { locked = false }
        }
    }

    func handle(_ phase: ScenePhase) {
        switch phase {
        case .inactive:
            shielded = true
        case .background:
            shielded = true
            leftAt = Date()
            Self.touch()
        case .active:
            shielded = false
            if let leftAt, Self.enabled, Date().timeIntervalSince(leftAt) > Self.grace {
                locked = true
            }
            leftAt = nil
            if locked { Task { await authenticate() } }
        @unknown default:
            break
        }
    }
}

struct LockScreen: View {
    let locked: Bool
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            Palette.bg0.ignoresSafeArea()
            VStack(spacing: 22) {
                BrandMark(size: \.title, app: "Finance App")
                if locked {
                    RoundButton(symbol: "faceid", label: "Desbloquear", action: onUnlock)
                    Text("Toca para desbloquear")
                        .hubFont(\.caption)
                        .foregroundStyle(Palette.textTertiary)
                }
            }
        }
        .transition(.opacity)
    }
}
#endif
