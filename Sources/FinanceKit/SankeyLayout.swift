import Foundation

public struct SankeyInsets: Equatable, Sendable {
    public var top: Double
    public var right: Double
    public var bottom: Double
    public var left: Double

    public init(top: Double, right: Double, bottom: Double, left: Double) {
        self.top = top
        self.right = right
        self.bottom = bottom
        self.left = left
    }

    public static let desktop = SankeyInsets(top: 12, right: 150, bottom: 12, left: 120)
    public static let mobile = SankeyInsets(top: 12, right: 140, bottom: 12, left: 110)
}

public struct SankeyConfig: Equatable, Sendable {
    public var margin: SankeyInsets
    public var nodeWidth: Double
    public var nodePadding: Double
    public var iterations: Int

    public init(margin: SankeyInsets = .desktop, nodeWidth: Double = 10, nodePadding: Double = 34, iterations: Int = 48) {
        self.margin = margin
        self.nodeWidth = nodeWidth
        self.nodePadding = nodePadding
        self.iterations = iterations
    }

    public static func height(for report: CashflowReport) -> Double {
        let rows: Double = Double(report.deepestColumnSize) * 58
        let margins: Double = SankeyInsets.desktop.top + SankeyInsets.desktop.bottom
        return max(340, rows + margins)
    }
}

public struct SankeyCarousel: Equatable, Sendable {
    public let width: Double
    public let offsets: [Double]

    public static let breakpoint = 640.0
    static let gutter = 20.0

    public static func make(boxWidth: Double, columns: Int, nodeWidth: Double = 10) -> SankeyCarousel? {
        guard boxWidth > 0, boxWidth < breakpoint, columns >= 3 else { return nil }
        let margin = SankeyInsets.mobile
        let step: Double = max(160, boxWidth - margin.right - gutter)
        let span: Double = Double(columns - 1) * step
        let width: Double = margin.left + span + nodeWidth + margin.right
        let last: Double = width - boxWidth
        var offsets: [Double] = [0]
        for j in 1..<(columns - 1) {
            let start: Double = margin.left + Double(j) * step - gutter
            offsets.append(min(start, last))
        }
        return SankeyCarousel(width: width, offsets: offsets)
    }

    public func nearest(to scroll: Double) -> Int {
        var best = 0
        for (index, offset) in offsets.enumerated() where abs(offset - scroll) < abs(offsets[best] - scroll) {
            best = index
        }
        return best
    }

    public func target(from scroll: Double, predicted: Double) -> Double {
        let current = nearest(to: scroll)
        let wanted = nearest(to: predicted)
        let index = wanted == current ? current : current + (wanted > current ? 1 : -1)
        return offsets[max(0, min(index, offsets.count - 1))]
    }
}

public enum SankeyLabelSide: Equatable, Sendable {
    case leading
    case trailing
}

public struct SankeyNodeFrame: Equatable, Sendable {
    public let id: String
    public let column: Int
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let labelSide: SankeyLabelSide
    public let isSink: Bool

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
}

public struct SankeyLinkPath: Equatable, Sendable {
    public let index: Int
    public let sourceX: Double
    public let sourceY: Double
    public let targetX: Double
    public let targetY: Double
    public let width: Double

    public var controlX: Double { (sourceX + targetX) / 2 }

    public func point(at t: Double) -> (x: Double, y: Double) {
        let u: Double = 1 - t
        let a: Double = u * u * u
        let b: Double = 3 * u * u * t
        let c: Double = 3 * u * t * t
        let d: Double = t * t * t
        let x: Double = a * sourceX + (b + c) * controlX + d * targetX
        let y: Double = (a + b) * sourceY + (c + d) * targetY
        return (x, y)
    }

    public func centerY(atX x: Double) -> Double? {
        guard x >= sourceX, x <= targetX, targetX > sourceX else { return nil }
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if point(at: mid).x < x { low = mid } else { high = mid }
        }
        return point(at: (low + high) / 2).y
    }
}

public struct SankeyLayout: Equatable, Sendable {
    public let width: Double
    public let height: Double
    public let columns: Int
    public let nodes: [SankeyNodeFrame]
    public let links: [SankeyLinkPath]

    public func node(_ id: String) -> SankeyNodeFrame? {
        nodes.first { $0.id == id }
    }

    public func hit(x: Double, y: Double, slop: Double = 8, labelWidth: ((SankeyNodeFrame) -> Double)? = nil) -> CashflowFocus? {
        var closest: SankeyNodeFrame?
        for frame in nodes {
            let inside: Bool = x >= frame.x - slop && x <= frame.maxX + slop && y >= frame.y - slop && y <= frame.maxY + slop
            guard inside else { continue }
            if closest == nil || abs(frame.midY - y) < abs(closest!.midY - y) { closest = frame }
        }
        if let closest { return .node(closest.id) }
        if let labelWidth, let id = labelHit(x: x, y: y, labelWidth: labelWidth) { return .node(id) }
        var best: (index: Int, distance: Double)?
        for link in links {
            guard let center = link.centerY(atX: x) else { continue }
            let distance: Double = abs(center - y)
            let reach: Double = max(link.width, 1) / 2 + slop
            guard distance <= reach else { continue }
            if best == nil || distance < best!.distance { best = (link.index, distance) }
        }
        return best.map { CashflowFocus.link($0.index) }
    }

    public func labelHit(x: Double, y: Double, labelWidth: (SankeyNodeFrame) -> Double) -> String? {
        for frame in nodes {
            let w: Double = labelWidth(frame)
            let left: Double = frame.labelSide == .leading ? frame.x - 8 - w : frame.maxX + 8
            let right: Double = left + w
            if x >= left && x <= right && abs(y - frame.midY) <= 20 { return frame.id }
        }
        return nil
    }

    private final class Item {
        let index: Int
        var depth = 0
        var x = 0.0
        var y = 0.0
        var dy = 0.0
        var value = 0.0
        var incoming: [Int] = []
        var outgoing: [Int] = []

        init(index: Int) { self.index = index }
    }

    public static func make(_ report: CashflowReport, width: Double, height: Double, config: SankeyConfig = SankeyConfig()) -> SankeyLayout {
        let margin = config.margin
        let innerWidth = max(width - margin.left - margin.right, 1)
        let innerHeight = max(height - margin.top - margin.bottom, 1)
        let index = Dictionary(report.nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let links = report.links.compactMap { link -> (source: Int, target: Int, value: Double)? in
            guard let s = index[link.source], let t = index[link.target] else { return nil }
            return (s, t, link.value)
        }
        let linkIndexes = report.links.indices.filter { index[report.links[$0].source] != nil && index[report.links[$0].target] != nil }
        guard !report.nodes.isEmpty else {
            return SankeyLayout(width: width, height: height, columns: 0, nodes: [], links: [])
        }

        let items = report.nodes.indices.map { Item(index: $0) }
        for (i, link) in links.enumerated() {
            items[link.source].outgoing.append(i)
            items[link.target].incoming.append(i)
        }
        for item in items {
            let inSum: Double = item.incoming.reduce(0.0) { (sum: Double, link: Int) -> Double in sum + links[link].value }
            let outSum: Double = item.outgoing.reduce(0.0) { (sum: Double, link: Int) -> Double in sum + links[link].value }
            item.value = max(inSum, outSum)
        }

        func deepen(_ item: Item, guardDepth: Int) {
            guard guardDepth < 64 else { return }
            for link in item.outgoing {
                let target = items[links[link].target]
                target.depth = max(item.depth + 1, target.depth)
                deepen(target, guardDepth: guardDepth + 1)
            }
        }
        for item in items where item.incoming.isEmpty { deepen(item, guardDepth: 0) }
        let maxDepth = items.map(\.depth).max() ?? 0
        if maxDepth >= 1 {
            let childWidth: Double = (innerWidth - config.nodeWidth) / Double(maxDepth)
            for item in items {
                if item.outgoing.isEmpty { item.depth = maxDepth }
                item.x = Double(item.depth) * childWidth
            }
        }

        var columns: [[Item]] = Array(repeating: [], count: maxDepth + 1)
        for item in items { columns[item.depth].append(item) }
        columns = columns.filter { !$0.isEmpty }

        var ratio: Double = .infinity
        for column in columns {
            let sum: Double = column.reduce(0.0) { (total: Double, item: Item) -> Double in total + item.value }
            guard sum > 0 else { continue }
            let gaps: Double = Double(column.count - 1) * config.nodePadding
            ratio = min(ratio, (innerHeight - gaps) / sum)
        }
        let yRatio: Double = ratio.isFinite ? max(ratio, 0) : 0
        for column in columns {
            for (i, item) in column.enumerated() {
                item.y = Double(i)
                item.dy = item.value * yRatio
            }
        }
        let linkWidths: [Double] = links.map { (link: (source: Int, target: Int, value: Double)) -> Double in link.value * yRatio }

        func resolve() {
            for column in columns {
                var y0 = 0.0
                for item in column {
                    let dy: Double = y0 - item.y
                    if dy > 0 { item.y += dy }
                    y0 = item.y + item.dy + config.nodePadding
                }
                y0 = innerHeight + config.nodePadding
                for item in column.reversed() {
                    let bottom: Double = item.y + item.dy + config.nodePadding
                    let dy: Double = bottom - y0
                    if dy > 0 {
                        item.y -= dy
                        y0 = item.y
                    } else {
                        break
                    }
                }
            }
        }

        func center(_ item: Item) -> Double { item.y + item.dy / 2 }

        func relaxRightToLeft(_ alpha: Double) {
            for column in columns.reversed() {
                for item in column where !item.outgoing.isEmpty {
                    var sum: Double = 0
                    var weighted: Double = 0
                    for link in item.outgoing {
                        let value: Double = links[link].value
                        sum += value
                        weighted += center(items[links[link].target]) * value
                    }
                    guard sum > 0 else { continue }
                    item.y += (weighted / sum - center(item)) * alpha
                }
            }
        }

        func relaxLeftToRight(_ alpha: Double) {
            for column in columns {
                for item in column where !item.incoming.isEmpty {
                    var sum: Double = 0
                    var weighted: Double = 0
                    for link in item.incoming {
                        let value: Double = links[link].value
                        sum += value
                        weighted += center(items[links[link].source]) * value
                    }
                    guard sum > 0 else { continue }
                    item.y += (weighted / sum - center(item)) * alpha
                }
            }
        }

        resolve()
        var alpha = 1.0
        for _ in 0..<max(config.iterations, 0) {
            alpha *= 0.99
            relaxRightToLeft(alpha)
            resolve()
            relaxLeftToRight(alpha)
            resolve()
        }

        var sourceOffset = Array(repeating: 0.0, count: links.count)
        var targetOffset = Array(repeating: 0.0, count: links.count)
        for item in items {
            let outgoing = item.outgoing.sorted { items[links[$0].target].y < items[links[$1].target].y }
            var sy = 0.0
            for link in outgoing {
                sourceOffset[link] = sy
                sy += linkWidths[link]
            }
            let incoming = item.incoming.sorted { items[links[$0].source].y < items[links[$1].source].y }
            var ty = 0.0
            for link in incoming {
                targetOffset[link] = ty
                ty += linkWidths[link]
            }
        }

        let frames = report.nodes.indices.map { i -> SankeyNodeFrame in
            let item = items[i]
            let root = item.incoming.isEmpty
            let sink = item.outgoing.isEmpty
            return SankeyNodeFrame(
                id: report.nodes[i].id,
                column: item.depth,
                x: item.x + margin.left,
                y: item.y + margin.top,
                width: config.nodeWidth,
                height: item.dy,
                labelSide: root && !sink ? .leading : .trailing,
                isSink: sink
            )
        }

        let paths = links.enumerated().map { i, link -> SankeyLinkPath in
            let source = items[link.source]
            let target = items[link.target]
            let w: Double = linkWidths[i]
            let sy: Double = source.y + sourceOffset[i] + w / 2 + margin.top
            let ty: Double = target.y + targetOffset[i] + w / 2 + margin.top
            return SankeyLinkPath(
                index: linkIndexes[i],
                sourceX: source.x + config.nodeWidth + margin.left,
                sourceY: sy,
                targetX: target.x + margin.left,
                targetY: ty,
                width: w
            )
        }

        return SankeyLayout(width: width, height: height, columns: maxDepth + 1, nodes: frames, links: paths)
    }
}

public struct ZoomBox: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var stageWidth: Double
    public var stageHeight: Double

    public init(x: Double, y: Double, w: Double, h: Double, stageWidth: Double, stageHeight: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.stageWidth = stageWidth
        self.stageHeight = stageHeight
    }
}

public struct ZoomTransform: Equatable, Sendable {
    public var tx: Double
    public var ty: Double
    public var scale: Double

    public init(tx: Double, ty: Double, scale: Double) {
        self.tx = tx
        self.ty = ty
        self.scale = scale
    }

    public static let identity = ZoomTransform(tx: 0, ty: 0, scale: 1)

    public static func grow(_ b: ZoomBox) -> ZoomTransform {
        let wanted: Double = (b.stageHeight * 0.7) / max(b.h, 8)
        let k: Double = min(6, max(1.8, wanted))
        let cx: Double = b.x + b.w / 2
        let cy: Double = b.y + b.h / 2
        return ZoomTransform(tx: b.stageWidth / 2 - k * cx, ty: b.stageHeight / 2 - k * cy, scale: k)
    }

    public static func shrink(_ b: ZoomBox) -> ZoomTransform {
        let s: Double = min(0.6, max(0.08, b.h / b.stageHeight))
        let cx: Double = b.x + b.w / 2
        let cy: Double = b.y + b.h / 2
        return ZoomTransform(tx: cx - s * b.stageWidth / 2, ty: cy - s * b.stageHeight / 2, scale: s)
    }

    public func then(_ inner: ZoomTransform) -> ZoomTransform {
        let x: Double = scale * inner.tx + tx
        let y: Double = scale * inner.ty + ty
        return ZoomTransform(tx: x, ty: y, scale: scale * inner.scale)
    }

    public func mix(_ other: ZoomTransform, _ t: Double) -> ZoomTransform {
        let x: Double = tx + (other.tx - tx) * t
        let y: Double = ty + (other.ty - ty) * t
        let k: Double = scale + (other.scale - scale) * t
        return ZoomTransform(tx: x, ty: y, scale: k)
    }
}

public enum ZoomMotion {
    public static let duration = 0.68

    public static func bezier(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func sample(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u: Double = 1 - t
            let first: Double = 3 * u * u * t * a
            let second: Double = 3 * u * t * t * b
            return first + second + t * t * t
        }
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if sample(mid, x1, x2) < x { low = mid } else { high = mid }
        }
        return sample((low + high) / 2, y1, y2)
    }

    public static func ease(_ t: Double) -> Double { bezier(t, 0.32, 0.72, 0, 1) }

    public static func easeOut(_ t: Double) -> Double { bezier(t, 0, 0, 0.58, 1) }

    public static let approachDuration = duration * 2

    public static func smooth(_ t: Double, from start: Double, to end: Double) -> Double {
        let x: Double = min(max((t - start) / (end - start), 0), 1)
        return x * x * (3 - 2 * x)
    }

    public static func cross(
        _ t: Double,
        from start: ZoomTransform,
        exit: ZoomTransform,
        enter: ZoomTransform
    ) -> (ghost: ZoomTransform, ghostOpacity: Double, entering: ZoomTransform, enteringOpacity: Double) {
        let e: Double = ease(t)
        let ghost: ZoomTransform = start.mix(exit, e)
        let anchored: ZoomTransform = ghost.then(enter)
        let entering: ZoomTransform = anchored.mix(.identity, e)
        let ghostOpacity: Double = 1 - smooth(t, from: 0.2, to: 0.85)
        let enteringOpacity: Double = smooth(t, from: 0.05, to: 0.6)
        return (ghost, ghostOpacity, entering, enteringOpacity)
    }

    public static func approachEase(_ t: Double) -> Double { bezier(t, 0.45, 0, 0.55, 1) }

    public static func approaching(_ t: Double, to transform: ZoomTransform) -> ZoomTransform {
        ZoomTransform.identity.mix(transform, approachEase(t))
    }

    public static func approached(elapsed: Double, to transform: ZoomTransform) -> ZoomTransform {
        approaching(min(max(elapsed / approachDuration, 0), 1), to: transform)
    }

    public static func leaving(_ t: Double, to transform: ZoomTransform) -> (transform: ZoomTransform, opacity: Double) {
        leaving(t, from: .identity, to: transform)
    }

    public static func leaving(_ t: Double, from start: ZoomTransform, to transform: ZoomTransform) -> (transform: ZoomTransform, opacity: Double) {
        let fade: Double = min(t / 0.6, 1)
        return (start.mix(transform, ease(t)), 1 - easeOut(fade))
    }

    public static func entering(_ t: Double, from transform: ZoomTransform) -> (transform: ZoomTransform, opacity: Double) {
        let fade: Double = min(t * duration / 0.3, 1)
        return (transform.mix(.identity, ease(t)), easeOut(fade))
    }
}
