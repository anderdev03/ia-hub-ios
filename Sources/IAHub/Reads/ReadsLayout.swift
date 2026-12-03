#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

enum ReadsLayout {
    static var windowControlsInset: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 64 : 0
    }
}
#endif
