import Foundation

public enum ReaderTheme: String, Codable, CaseIterable, Sendable {
    case sepia
    case dark
    case black

    public var label: String {
        switch self {
        case .sepia: return "Sepia"
        case .dark: return "Oscuro"
        case .black: return "Negro"
        }
    }

    public var background: UInt32 {
        switch self {
        case .sepia: return 0xF1E7D0
        case .dark: return 0x202021
        case .black: return 0x000000
        }
    }

    public var text: UInt32 {
        switch self {
        case .sepia: return 0x5B4636
        case .dark: return 0xD5C4A1
        case .black: return 0xB8AB92
        }
    }

    public var isDark: Bool { self == .dark || self == .black }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ReaderTheme(rawValue: raw) ?? .sepia
    }
}

public enum ReaderFont: String, Codable, CaseIterable, Sendable {
    case book
    case serif
    case sans
    case dyslexic
    case iowan
    case palatino
    case georgia
    case charter
    case avenir
    case helvetica

    public var label: String {
        switch self {
        case .book: return "Original"
        case .serif: return "Serif"
        case .sans: return "Sans"
        case .dyslexic: return "Legible"
        case .iowan: return "Iowan"
        case .palatino: return "Palatino"
        case .georgia: return "Georgia"
        case .charter: return "Charter"
        case .avenir: return "Avenir"
        case .helvetica: return "Helvética"
        }
    }

    public var systemName: String? {
        switch self {
        case .iowan: return "Iowan Old Style"
        case .palatino: return "Palatino"
        case .georgia: return "Georgia"
        case .charter: return "Charter"
        case .avenir: return "Avenir Next"
        case .helvetica: return "Helvetica Neue"
        default: return nil
        }
    }
}

public enum ReaderImageMode: String, Codable, CaseIterable, Sendable {
    case normal
    case darken
    case invert

    public var label: String {
        switch self {
        case .normal: return "Normal"
        case .darken: return "Oscurecer"
        case .invert: return "Invertir"
        }
    }
}

public struct ReaderSettings: Codable, Equatable, Sendable {
    public var theme: ReaderTheme = .dark
    public var font: ReaderFont = .serif
    public var fontScale: Double = 1.0
    public var lineHeight: Double = 1.4
    public var margins: Double = 1.0
    public var scroll: Bool = false
    public var fontWeight: Double = 1.0
    public var twoColumns: Bool = true
    public var highlightLine: Bool = false
    public var imageMode: ReaderImageMode = .darken

    public static let fontScaleRange = 0.7...2.4
    public static let lineHeightRange = 1.0...2.0
    public static let marginsRange = 0.0...3.0
    public static let fontWeightRange = 0.6...1.8

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case theme, font, fontScale, lineHeight, margins, scroll, imageMode, fontWeight, twoColumns, highlightLine
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        theme = (try? values.decodeIfPresent(ReaderTheme.self, forKey: .theme)) ?? theme
        font = (try? values.decodeIfPresent(ReaderFont.self, forKey: .font)) ?? font
        fontScale = (try? values.decodeIfPresent(Double.self, forKey: .fontScale)) ?? fontScale
        lineHeight = (try? values.decodeIfPresent(Double.self, forKey: .lineHeight)) ?? lineHeight
        margins = (try? values.decodeIfPresent(Double.self, forKey: .margins)) ?? margins
        scroll = (try? values.decodeIfPresent(Bool.self, forKey: .scroll)) ?? scroll
        imageMode = (try? values.decodeIfPresent(ReaderImageMode.self, forKey: .imageMode)) ?? imageMode
        fontWeight = (try? values.decodeIfPresent(Double.self, forKey: .fontWeight)) ?? fontWeight
        twoColumns = (try? values.decodeIfPresent(Bool.self, forKey: .twoColumns)) ?? twoColumns
        highlightLine = (try? values.decodeIfPresent(Bool.self, forKey: .highlightLine)) ?? highlightLine
    }

    public mutating func stepFont(_ direction: Int) {
        fontScale = ReaderSettings.step(fontScale, direction, 0.1, ReaderSettings.fontScaleRange)
    }

    public mutating func stepLineHeight(_ direction: Int) {
        lineHeight = ReaderSettings.step(lineHeight, direction, 0.1, ReaderSettings.lineHeightRange)
    }

    public mutating func stepFontWeight(_ direction: Int) {
        fontWeight = ReaderSettings.step(fontWeight, direction, 0.1, ReaderSettings.fontWeightRange)
    }

    public mutating func stepMargins(_ direction: Int) {
        margins = ReaderSettings.step(margins, direction, 0.25, ReaderSettings.marginsRange)
    }

    public var invertImages: Bool { theme.isDark && imageMode == .invert }

    public var fontPercent: Int { Int((fontScale * 100).rounded()) }

    public static func step(_ value: Double, _ direction: Int, _ amount: Double, _ range: ClosedRange<Double>) -> Double {
        let next = ((value + Double(direction) * amount) * 100).rounded() / 100
        return min(max(next, range.lowerBound), range.upperBound)
    }

    public func encoded() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decode(_ text: String?) -> ReaderSettings {
        guard let data = text?.data(using: .utf8),
              let value = try? JSONDecoder().decode(ReaderSettings.self, from: data)
        else { return ReaderSettings() }
        return value
    }
}
