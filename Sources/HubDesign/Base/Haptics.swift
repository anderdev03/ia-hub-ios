#if canImport(SwiftUI) && canImport(UIKit)
import UIKit

@MainActor
public enum Haptics {
    public static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    public static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
#elseif canImport(SwiftUI)
public enum Haptics {
    public static func tap() {}
    public static func selection() {}
    public static func success() {}
}
#endif
