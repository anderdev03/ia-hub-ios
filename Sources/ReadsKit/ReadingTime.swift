import Foundation

public enum ReadingTime {
    public static let charactersPerPosition = 1024.0
    public static let defaultCharactersPerMinute = 1300.0

    public static func minutes(positionsLeft: Int, charactersPerMinute: Double = defaultCharactersPerMinute) -> Int {
        guard positionsLeft > 0 else { return 0 }
        let speed = max(charactersPerMinute, 200)
        return Int((Double(positionsLeft) * charactersPerPosition / speed).rounded(.up))
    }

    public static func text(minutes: Int) -> String {
        if minutes <= 0 { return "menos de 1 min" }
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    public static func leftText(positionsLeft: Int, charactersPerMinute: Double = defaultCharactersPerMinute) -> String {
        text(minutes: minutes(positionsLeft: positionsLeft, charactersPerMinute: charactersPerMinute))
    }
}

public struct ChapterPositions: Equatable, Sendable {
    public var starts: [Int]
    public var counts: [Int]

    public init(starts: [Int], counts: [Int]) {
        self.starts = starts
        self.counts = counts
    }

    public init(counts: [Int]) {
        var running = 1
        var starts = [Int]()
        for count in counts {
            starts.append(running)
            running += count
        }
        self.init(starts: starts, counts: counts)
    }

    public func positionsLeft(inChapter index: Int, at position: Int) -> Int? {
        guard starts.indices.contains(index), counts.indices.contains(index) else { return nil }
        return max(starts[index] + counts[index] - 1 - position, 0)
    }
}
