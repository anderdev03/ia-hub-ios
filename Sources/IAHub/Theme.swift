#if canImport(SwiftUI)
import SwiftUI

extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

enum Theme {
    static let bg = Color(hex: 0x202021)
    static let fg = Color(hex: 0xEBDBB2)
    static let dim = Color(hex: 0x7C6F64)
    static let muted = Color(hex: 0xA89984)
    static let tan = Color(hex: 0xCFC3AB)
    static let sage = Color(hex: 0x87AF87)
    static let error = Color(hex: 0xD3869B)

    static let mono = Font.system(size: 16, design: .monospaced)
    static let monoSmall = Font.system(size: 12, design: .monospaced)
    static let monoDate = Font.system(size: 13.6, design: .monospaced)
    static let monoNote = Font.system(size: 13.6, design: .monospaced)
}
#endif
