import Foundation

public enum SVGPathCommand: Equatable, Sendable {
    case move(Double, Double)
    case line(Double, Double)
    case curve(Double, Double, Double, Double, Double, Double)
    case close
}

public enum SVGPathParser {
    public static func parse(_ d: String) -> [SVGPathCommand] {
        var commands: [SVGPathCommand] = []
        var command: Character?
        var numbers: [Double] = []
        var token = ""

        func flushToken() {
            if !token.isEmpty, let value = Double(token) { numbers.append(value) }
            token = ""
        }

        func flushCommand() {
            flushToken()
            defer { numbers = [] }
            guard let command else { return }
            switch command {
            case "M" where numbers.count >= 2: commands.append(.move(numbers[0], numbers[1]))
            case "L" where numbers.count >= 2: commands.append(.line(numbers[0], numbers[1]))
            case "C" where numbers.count >= 6: commands.append(.curve(numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5]))
            case "Z": commands.append(.close)
            default: break
            }
        }

        for ch in d {
            if ch.isLetter {
                flushCommand()
                command = ch
            } else if ch == "," || ch == " " {
                flushToken()
            } else if ch == "-" {
                flushToken()
                token.append(ch)
            } else {
                token.append(ch)
            }
        }
        flushCommand()
        return commands
    }
}

public enum BodyView: String, Equatable, Sendable {
    case front
    case back
}

public struct BodyRegion: Equatable, Sendable {
    public let view: BodyView
    public let paths: [String]
    public let anchorX: Double
    public let anchorY: Double
    public let extraView: BodyView?
    public let extraPaths: [String]
}

public struct BodyHighlight: Identifiable, Equatable, Sendable {
    public let muscle: String
    public let view: BodyView
    public let paths: [String]
    public let opacity: Double

    public var id: String { "\(muscle):\(view.rawValue)" }
}

public struct BodyCallout: Identifiable, Equatable, Sendable {
    public let item: MuscleVolumeItem
    public let anchorX: Double
    public let anchorY: Double
    public let boxY: Double

    public var id: String { item.muscle }
}

public struct BodyLayout: Equatable, Sendable {
    public let highlights: [BodyHighlight]
    public let left: [BodyCallout]
    public let right: [BodyCallout]
}

public enum BodyMap {
    public static let frontX = -30.0
    public static let backX = 230.0
    public static let boxWidth = 140.0
    public static let boxHeight = 46.0
    public static let viewHeight = 540.0
    public static let wideWidth = 800.0
    public static let narrowX = 150.0
    public static let narrowWidth = 500.0
    public static let calloutGap = 6.0

    public static let shoulder = "M342,102 C364,100 384,108 388,130 C388,146 380,154 372,158 L350,142 C346,126 344,112 342,102 Z"
    public static let upperArm = "M368,160 C380,156 392,160 394,176 L392,206 L374,210 C368,190 366,172 368,160 Z"
    public static let forearm = "M374,218 L394,216 C400,244 406,270 410,292 L394,296 C386,270 378,244 374,218 Z"

    private static func region(_ view: BodyView, _ paths: [String], _ ax: Double, _ ay: Double, extra: (BodyView, [String])? = nil) -> BodyRegion {
        BodyRegion(view: view, paths: paths, anchorX: ax, anchorY: ay, extraView: extra?.0, extraPaths: extra?.1 ?? [])
    }

    public static let regions: [String: BodyRegion] = [
        "neck": region(.front, ["M291,80 L309,80 L311,96 L289,96 Z"], 296, 88),
        "shoulders": region(.front, [shoulder], 372, 120, extra: (.back, [shoulder])),
        "chest": region(.front, ["M302,112 L340,106 C350,126 348,150 340,164 C325,170 308,166 302,160 Z"], 326, 138),
        "biceps": region(.front, [upperArm], 380, 184),
        "forearms": region(.front, [forearm], 392, 254, extra: (.back, [forearm])),
        "abdominals": region(.front, ["M302,170 L336,174 C336,204 334,236 328,264 L302,270 Z"], 318, 220),
        "adductors": region(.front, ["M301,300 L310,300 L313,384 L303,384 Z"], 306, 340),
        "quadriceps": region(.front, ["M312,298 L346,294 C350,332 344,372 336,394 L314,394 C312,360 310,330 312,298 Z"], 330, 346),
        "traps": region(.back, ["M301,90 L313,93 L345,108 L334,128 L316,142 L301,152 Z"], 322, 114),
        "lats": region(.back, ["M301,188 L324,178 L342,152 C350,190 342,232 328,256 L301,256 Z"], 328, 206),
        "middle back": region(.back, ["M301,154 L320,146 L338,152 L322,178 L301,186 Z"], 316, 164),
        "lower back": region(.back, ["M301,258 L328,256 L328,280 L301,286 Z"], 314, 270),
        "triceps": region(.back, [upperArm], 380, 184),
        "glutes": region(.back, ["M301,288 L344,284 C350,308 344,328 330,336 L301,334 Z"], 322, 310),
        "abductors": region(.back, ["M346,284 L358,292 L354,326 L342,332 Z"], 350, 308),
        "hamstrings": region(.back, ["M303,340 L346,338 C348,362 342,382 336,398 L310,398 C306,376 304,358 303,340 Z"], 326, 368),
        "calves": region(.back, ["M308,408 L336,406 C338,440 332,470 326,490 L312,490 C308,462 306,436 308,408 Z"], 322, 446),
    ]

    public static let body = [
        "M300,78 L311,80 L312,96 C345,100 372,104 372,132 L346,164 C340,200 338,240 348,296 L300,298 Z",
        "M372,110 C392,112 396,140 394,214 L410,300 L414,330 L398,332 L384,300 L372,226 L368,150 Z",
        "M300,296 L350,294 C352,340 346,380 338,400 C336,440 332,480 328,504 L334,520 L312,520 L310,500 C308,460 306,430 306,400 L302,330 Z",
    ]

    public static let headCenterX = 300.0
    public static let headCenterY = 52.0
    public static let headRadiusX = 21.0
    public static let headRadiusY = 27.0

    public static func originX(_ view: BodyView) -> Double {
        view == .front ? frontX : backX
    }

    public static func opacity(sets: Int, top: Int) -> Double {
        0.25 + 0.7 * (Double(sets) / Double(max(top, 1)))
    }

    public static func mirror(_ x: Double) -> Double { 600 - x }

    public static func place(_ items: [(item: MuscleVolumeItem, ax: Double, ay: Double)]) -> [BodyCallout] {
        let sorted = items.sorted { $0.ay < $1.ay }
        var out: [(item: MuscleVolumeItem, ax: Double, ay: Double, boxY: Double)] = []
        var previous = -Double.infinity
        for entry in sorted {
            let y = max(entry.ay - boxHeight / 2, previous + boxHeight + calloutGap, 0)
            out.append((entry.item, entry.ax, entry.ay, y))
            previous = y
        }
        var limit = viewHeight - boxHeight
        for i in stride(from: out.count - 1, through: 0, by: -1) {
            if out[i].boxY > limit { out[i].boxY = limit }
            limit = out[i].boxY - boxHeight - calloutGap
        }
        return out.map { BodyCallout(item: $0.item, anchorX: $0.ax, anchorY: $0.ay, boxY: $0.boxY) }
    }

    public static func layout(_ muscles: [MuscleVolumeItem]) -> BodyLayout {
        let top = muscles.map(\.sets).max() ?? 0
        let drawn = muscles.compactMap { item -> (MuscleVolumeItem, BodyRegion, Double)? in
            guard let region = regions[item.muscle] else { return nil }
            return (item, region, opacity(sets: item.sets, top: top))
        }
        var highlights: [BodyHighlight] = []
        for (item, region, alpha) in drawn {
            highlights.append(BodyHighlight(muscle: item.muscle, view: region.view, paths: region.paths, opacity: alpha))
            if let extra = region.extraView {
                highlights.append(BodyHighlight(muscle: item.muscle, view: extra, paths: region.extraPaths, opacity: alpha))
            }
        }
        let left = place(drawn.filter { $0.1.view == .front }.map { ($0.0, mirror($0.1.anchorX) + frontX, $0.1.anchorY) })
        let right = place(drawn.filter { $0.1.view == .back }.map { ($0.0, $0.1.anchorX + backX, $0.1.anchorY) })
        return BodyLayout(highlights: highlights, left: left, right: right)
    }
}
