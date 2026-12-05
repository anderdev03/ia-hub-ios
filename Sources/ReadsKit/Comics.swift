import Foundation

public enum BookKind: String, Codable, Sendable, CaseIterable {
    case book
    case comic

    public static let comicExtensions: Set<String> = ["cbz"]
    public static let allExtensions: Set<String> = ["epub", "cbz"]

    public static func from(fileName: String) -> BookKind {
        comicExtensions.contains((fileName as NSString).pathExtension.lowercased()) ? .comic : .book
    }

    public var label: String {
        switch self {
        case .book: return "Libros"
        case .comic: return "Cómics"
        }
    }
}

public extension Book {
    var resolvedKind: BookKind { kind ?? BookKind.from(fileName: fileName) }
    var isComic: Bool { resolvedKind == .comic }
}

public struct ComicSpread: Equatable, Sendable {
    /// Páginas del par en orden de lectura (la primera que se lee va primero).
    public var pages: [Int]

    public init(pages: [Int]) {
        self.pages = pages
    }

    public var first: Int { pages.first ?? 0 }
}

public enum ComicLayout {
    /// Agrupa las páginas en vistas. En página doble la portada va sola y el resto se emparejan.
    public static func spreads(pageCount: Int, double: Bool) -> [ComicSpread] {
        guard pageCount > 0 else { return [] }
        guard double else { return (0..<pageCount).map { ComicSpread(pages: [$0]) } }
        var result = [ComicSpread(pages: [0])]
        var next = 1
        while next < pageCount {
            if next + 1 < pageCount {
                result.append(ComicSpread(pages: [next, next + 1]))
                next += 2
            } else {
                result.append(ComicSpread(pages: [next]))
                next += 1
            }
        }
        return result
    }

    public static func spreadIndex(containing page: Int, in spreads: [ComicSpread]) -> Int {
        spreads.firstIndex { $0.pages.contains(page) } ?? 0
    }

    /// Progreso de 0 a 1: la última página es 1.
    public static func progress(page: Int, count: Int) -> Double {
        guard count > 1 else { return count == 1 ? 1 : 0 }
        return min(max(Double(page) / Double(count - 1), 0), 1)
    }

    public static func page(forProgress progress: Double, count: Int) -> Int {
        guard count > 1 else { return 0 }
        return min(max(Int((progress * Double(count - 1)).rounded()), 0), count - 1)
    }

    public static func locator(page: Int) -> String { "page:\(page)" }

    public static func remotePage(
        progress: String,
        percentage: Double,
        count: Int,
        fromOtherDevice: Bool,
        remoteDate: Date?,
        localDate: Date?,
        localPage: Int
    ) -> Int? {
        guard fromOtherDevice, count > 0, let remoteDate else { return nil }
        if let localDate, remoteDate <= localDate { return nil }
        let page = page(fromLocator: progress, count: count) ?? page(forProgress: percentage, count: count)
        return page == localPage ? nil : page
    }

    public static func page(fromLocator locator: String?, count: Int) -> Int? {
        guard let locator, locator.hasPrefix("page:"), let value = Int(locator.dropFirst(5)), count > 0 else { return nil }
        return min(max(value, 0), count - 1)
    }

    /// Sentido en que cambia el índice de la vista al pulsar el borde izquierdo (-1) o derecho (+1).
    public static func step(forTapAtFraction fraction: Double, rtl: Bool) -> Int? {
        if fraction < 0.28 { return rtl ? 1 : -1 }
        if fraction > 0.72 { return rtl ? -1 : 1 }
        return nil
    }
}
