import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct ChapterIndex: Sendable {
    struct TextRun: Sendable {
        let steps: [XPointer.Step]
        let textIndex: Int
        let start: Int
        let length: Int
        let text: String
    }

    private let runs: [TextRun]
    private let elements: [[XPointer.Step]: Int]
    public let totalCharacters: Int

    public init?(xhtml: Data) {
        let builder = TreeBuilder()
        let parser = XMLParser(data: xhtml)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = builder
        guard parser.parse(), !builder.failed, let body = builder.body else { return nil }
        var runs = [TextRun]()
        var elements = [[XPointer.Step]: Int]()
        var cursor = 0
        ChapterIndex.walk(body, steps: [XPointer.Step(name: "body", index: 1)], cursor: &cursor, runs: &runs, elements: &elements)
        self.runs = runs
        self.elements = elements
        self.totalCharacters = cursor
    }

    public func fraction(for pointer: XPointer) -> Double? {
        guard totalCharacters > 0, let position = characterPosition(for: pointer) else { return nil }
        return min(max(Double(position) / Double(totalCharacters), 0), 1)
    }

    public func pointer(forFraction fraction: Double, fragment: Int) -> XPointer? {
        guard totalCharacters > 0, !runs.isEmpty else { return nil }
        let target = Int((min(max(fraction, 0), 1) * Double(totalCharacters)).rounded(.down))
        let run = runs.last { $0.start <= target } ?? runs[0]
        let offset = min(max(target - run.start, 0), run.length)
        return XPointer(fragment: fragment, steps: run.steps, textIndex: run.textIndex > 1 ? run.textIndex : nil, offset: offset)
    }

    public func pointer(forSnippet snippet: String, near fraction: Double, fragment: Int) -> XPointer? {
        guard totalCharacters > 0 else { return nil }
        let squashed = ChapterIndex.squash(snippet)
        for length in [40, 24, 12] {
            let needle = String(squashed.prefix(length))
            guard needle.count >= min(length, 6) || needle.count == squashed.count, !needle.isEmpty else { continue }
            var best: (distance: Double, run: TextRun, offset: Int)?
            for run in runs {
                let text = ChapterIndex.squash(run.text)
                guard let range = text.range(of: needle) else { continue }
                let offset = text.distance(from: text.startIndex, to: range.lowerBound)
                let position = Double(run.start + offset) / Double(totalCharacters)
                let distance = abs(position - fraction)
                if best == nil || distance < best!.distance { best = (distance, run, offset) }
            }
            if let best {
                return XPointer(
                    fragment: fragment,
                    steps: best.run.steps,
                    textIndex: best.run.textIndex > 1 ? best.run.textIndex : nil,
                    offset: best.offset
                )
            }
        }
        return nil
    }

    static func squash(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    public struct Anchor: Equatable, Sendable {
        public let cssSelector: String
        public let highlight: String
        public let before: String
        public let fraction: Double
    }

    public static let snippetLength = 48
    public static let contextLength = 24

    public func anchor(for pointer: XPointer) -> Anchor? {
        guard totalCharacters > 0, let first = pointer.steps.first, first.name == "body" else { return nil }
        var resolved = [XPointer.Step]()
        for step in pointer.steps {
            let candidate = resolved + [step]
            guard elements[candidate] != nil else { break }
            resolved = candidate
        }
        guard !resolved.isEmpty else { return nil }
        var run: TextRun?
        var offset = 0
        if resolved.count == pointer.steps.count, let wanted = pointer.offset,
           let exact = runs.first(where: { $0.steps == resolved && $0.textIndex == (pointer.textIndex ?? 1) }) {
            run = exact
            offset = min(max(wanted, 0), exact.length)
        } else {
            run = runs.first { $0.steps.starts(with: resolved) }
        }
        guard let run else { return nil }
        let characters = Array(run.text)
        var from = min(offset, max(characters.count - 1, 0))
        if from < 0 { from = 0 }
        let end = min(from + ChapterIndex.snippetLength, characters.count)
        let highlight = String(characters[from..<end])
        let contextStart = max(from - ChapterIndex.contextLength, 0)
        let before = String(characters[contextStart..<from])
        let fraction = min(max(Double(run.start + offset) / Double(totalCharacters), 0), 1)
        return Anchor(
            cssSelector: ChapterIndex.cssSelector(for: run.steps),
            highlight: highlight,
            before: before,
            fraction: fraction
        )
    }

    public static func cssSelector(for steps: [XPointer.Step]) -> String {
        steps.enumerated().map { position, step in
            position == 0 ? step.name : "\(step.name):nth-of-type(\(step.index))"
        }.joined(separator: " > ")
    }

    private func characterPosition(for pointer: XPointer) -> Int? {
        guard let first = pointer.steps.first, first.name == "body" else { return nil }
        var resolved = [XPointer.Step]()
        var start = 0
        for step in pointer.steps {
            let candidate = resolved + [step]
            guard let value = elements[candidate] else { break }
            resolved = candidate
            start = value
        }
        guard !resolved.isEmpty else { return nil }
        guard resolved.count == pointer.steps.count, let offset = pointer.offset else { return start }
        let wanted = pointer.textIndex ?? 1
        if let run = runs.first(where: { $0.steps == resolved && $0.textIndex == wanted }) {
            return run.start + min(max(offset, 0), run.length)
        }
        return start
    }

    private static func walk(
        _ node: Node,
        steps: [XPointer.Step],
        cursor: inout Int,
        runs: inout [TextRun],
        elements: inout [[XPointer.Step]: Int]
    ) {
        elements[steps] = cursor
        var counts = [String: Int]()
        var textCount = 0
        for child in node.children {
            switch child {
            case .text(let value):
                textCount += 1
                runs.append(TextRun(steps: steps, textIndex: textCount, start: cursor, length: value.count, text: value))
                cursor += value.count
            case .element(let element):
                counts[element.name, default: 0] += 1
                let step = XPointer.Step(name: element.name, index: counts[element.name] ?? 1)
                walk(element, steps: steps + [step], cursor: &cursor, runs: &runs, elements: &elements)
            }
        }
    }
}

private final class Node {
    enum Child {
        case element(Node)
        case text(String)
    }

    let name: String
    var children = [Child]()

    init(name: String) {
        self.name = name
    }
}

private final class TreeBuilder: NSObject, XMLParserDelegate {
    var body: Node?
    var failed = false
    private var stack = [Node]()
    private var buffer = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        flush()
        let node = Node(name: elementName)
        if let parent = stack.last {
            parent.children.append(.element(node))
        }
        if elementName == "body", body == nil { body = node }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        flush()
        _ = stack.popLast()
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        failed = true
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        buffer += String(decoding: CDATABlock, as: UTF8.self)
    }

    private func flush() {
        defer { buffer = "" }
        guard let parent = stack.last, !buffer.isEmpty else { return }
        guard buffer.contains(where: { !$0.isWhitespace }) else { return }
        parent.children.append(.text(buffer))
    }
}
