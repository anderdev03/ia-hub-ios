import Foundation

public struct XPointer: Equatable, Sendable {
    public struct Step: Hashable, Sendable {
        public var name: String
        public var index: Int

        public init(name: String, index: Int = 1) {
            self.name = name
            self.index = index
        }
    }

    public var fragment: Int
    public var steps: [Step]
    public var textIndex: Int?
    public var offset: Int?

    public init(fragment: Int, steps: [Step], textIndex: Int? = nil, offset: Int? = nil) {
        self.fragment = fragment
        self.steps = steps
        self.textIndex = textIndex
        self.offset = offset
    }

    public init?(parsing text: String) {
        let segments = text.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard segments.count >= 2, segments[0] == "body" else { return nil }
        guard let fragmentStep = XPointer.parseStep(segments[1]), fragmentStep.name == "DocFragment" else { return nil }
        var steps = [Step]()
        var textIndex: Int?
        var offset: Int?
        for (position, segment) in segments.dropFirst(2).enumerated() {
            let isLast = position == segments.count - 3
            if segment.hasPrefix("text()") {
                guard isLast else { return nil }
                let rest = String(segment.dropFirst(6))
                let parsed = XPointer.parseTextTail(rest)
                textIndex = parsed.index
                offset = parsed.offset
            } else if isLast, let dot = segment.lastIndex(of: "."), let value = Int(segment[segment.index(after: dot)...]) {
                guard let step = XPointer.parseStep(String(segment[..<dot])) else { return nil }
                steps.append(step)
                offset = value
            } else {
                guard let step = XPointer.parseStep(segment) else { return nil }
                steps.append(step)
            }
        }
        self.init(fragment: fragmentStep.index, steps: steps, textIndex: textIndex, offset: offset)
    }

    public var description: String {
        var result = "/body/DocFragment[\(fragment)]"
        for step in steps {
            result += "/\(step.name)"
            if step.index > 1 { result += "[\(step.index)]" }
        }
        if let offset {
            result += "/text()"
            if let textIndex, textIndex > 1 { result += "[\(textIndex)]" }
            result += ".\(offset)"
        }
        return result
    }

    private static func parseStep(_ segment: String) -> Step? {
        guard !segment.isEmpty else { return nil }
        guard let open = segment.firstIndex(of: "[") else {
            return Step(name: segment, index: 1)
        }
        guard segment.hasSuffix("]"), let index = Int(segment[segment.index(after: open)..<segment.index(before: segment.endIndex)]), index >= 1 else {
            return nil
        }
        return Step(name: String(segment[..<open]), index: index)
    }

    private static func parseTextTail(_ tail: String) -> (index: Int?, offset: Int?) {
        var index: Int?
        var rest = Substring(tail)
        if rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
            index = Int(rest[rest.index(after: rest.startIndex)..<close])
            rest = rest[rest.index(after: close)...]
        }
        var offset: Int?
        if rest.hasPrefix(".") { offset = Int(rest.dropFirst()) }
        return (index, offset ?? 0)
    }
}
