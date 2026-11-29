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
}

public struct SankeyConfig: Equatable, Sendable {
    public var margin: SankeyInsets
    public var nodeWidth: Double
    public var nodePadding: Double
    public var minNodeHeight: Double
    public var minWidth: Double
    public var minHeight: Double
    public var rowHeight: Double

    public init(
        margin: SankeyInsets = SankeyInsets(top: 12, right: 150, bottom: 12, left: 120),
        nodeWidth: Double = 10,
        nodePadding: Double = 22,
        minNodeHeight: Double = 2,
        minWidth: Double = 760,
        minHeight: Double = 320,
        rowHeight: Double = 44
    ) {
        self.margin = margin
        self.nodeWidth = nodeWidth
        self.nodePadding = nodePadding
        self.minNodeHeight = minNodeHeight
        self.minWidth = minWidth
        self.minHeight = minHeight
        self.rowHeight = rowHeight
    }

    public func size(for report: CashflowReport, availableWidth: Double) -> (width: Double, height: Double) {
        let height = max(minHeight, Double(report.deepestColumnSize) * rowHeight + margin.top + margin.bottom)
        return (max(minWidth, availableWidth), height)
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
        let u = 1 - t
        let a = u * u * u
        let b = 3 * u * u * t
        let c = 3 * u * t * t
        let d = t * t * t
        return (
            a * sourceX + (b + c) * controlX + d * targetX,
            (a + b) * sourceY + (c + d) * targetY
        )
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
    public let nodes: [SankeyNodeFrame]
    public let links: [SankeyLinkPath]

    public func node(_ id: String) -> SankeyNodeFrame? {
        nodes.first { $0.id == id }
    }

    public func hit(x: Double, y: Double, slop: Double = 6) -> CashflowFocus? {
        if let node = nodes.first(where: {
            x >= $0.x - slop && x <= $0.maxX + slop && y >= $0.y - slop && y <= $0.maxY + slop
        }) {
            return .node(node.id)
        }
        let candidates = links.compactMap { link -> (Int, Double)? in
            guard let center = link.centerY(atX: x) else { return nil }
            let distance = abs(center - y)
            return distance <= max(link.width, 1) / 2 + slop ? (link.index, distance) : nil
        }
        return candidates.min { $0.1 < $1.1 }.map { .link($0.0) }
    }

    public static func make(_ report: CashflowReport, width: Double, height: Double, config: SankeyConfig = SankeyConfig()) -> SankeyLayout {
        guard !report.nodes.isEmpty else {
            return SankeyLayout(width: width, height: height, nodes: [], links: [])
        }
        let margin = config.margin
        let top = margin.top
        let bottom = height - margin.bottom
        let innerHeight = max(bottom - top, 1)
        let usedColumns = Array(Set(report.nodes.map(\.kind.column))).sorted()
        let columnIndex = Dictionary(uniqueKeysWithValues: usedColumns.enumerated().map { ($1, $0) })
        let columnCount = usedColumns.count
        let order = Dictionary(uniqueKeysWithValues: report.nodes.enumerated().map { ($1.id, $0) })

        var columns = Array(repeating: [CashflowNode](), count: columnCount)
        for node in report.nodes {
            columns[columnIndex[node.kind.column] ?? 0].append(node)
        }

        let scale = columns.compactMap { column -> Double? in
            let total = column.reduce(0) { $0 + max($1.value, 0) }
            guard total > 0 else { return nil }
            return max(innerHeight - Double(column.count - 1) * config.nodePadding, 1) / total
        }.min() ?? 0

        let step = columnCount > 1 ? (width - margin.left - margin.right - config.nodeWidth) / Double(columnCount - 1) : 0
        var y: [String: Double] = [:]
        var h: [String: Double] = [:]
        var x: [String: Double] = [:]

        for (index, column) in columns.enumerated() {
            let heights = column.map { max(max($0.value, 0) * scale, config.minNodeHeight) }
            let total = heights.reduce(0, +) + Double(max(column.count - 1, 0)) * config.nodePadding
            var cursor = top + max((innerHeight - total) / 2, 0)
            for (node, nodeHeight) in zip(column, heights) {
                y[node.id] = cursor
                h[node.id] = nodeHeight
                x[node.id] = margin.left + Double(index) * step
                cursor += nodeHeight + config.nodePadding
            }
        }

        func linkWidth(_ link: CashflowLink) -> Double { max(link.value, 0) * scale }

        func outgoingOffsets() -> [Int: Double] {
            var offsets: [Int: Double] = [:]
            for node in report.nodes {
                var cursor = y[node.id] ?? 0
                let outgoing = report.links.indices
                    .filter { report.links[$0].source == node.id }
                    .sorted { (y[report.links[$0].target] ?? 0, order[report.links[$0].target] ?? 0) < (y[report.links[$1].target] ?? 0, order[report.links[$1].target] ?? 0) }
                for index in outgoing {
                    let w = linkWidth(report.links[index])
                    offsets[index] = cursor + w / 2
                    cursor += w
                }
            }
            return offsets
        }

        func incomingOffsets() -> [Int: Double] {
            var offsets: [Int: Double] = [:]
            for node in report.nodes {
                var cursor = y[node.id] ?? 0
                let incoming = report.links.indices
                    .filter { report.links[$0].target == node.id }
                    .sorted { (y[report.links[$0].source] ?? 0, order[report.links[$0].source] ?? 0) < (y[report.links[$1].source] ?? 0, order[report.links[$1].source] ?? 0) }
                for index in incoming {
                    let w = linkWidth(report.links[index])
                    offsets[index] = cursor + w / 2
                    cursor += w
                }
            }
            return offsets
        }

        func resolve(_ column: [CashflowNode]) {
            var cursor = top
            for node in column {
                let start = max(y[node.id] ?? top, cursor)
                y[node.id] = start
                cursor = start + (h[node.id] ?? 0) + config.nodePadding
            }
            var limit = bottom
            for node in column.reversed() {
                let nodeHeight = h[node.id] ?? 0
                let start = min(y[node.id] ?? top, limit - nodeHeight)
                y[node.id] = start
                limit = start - config.nodePadding
            }
            cursor = top
            for node in column {
                let start = max(y[node.id] ?? top, cursor)
                y[node.id] = start
                cursor = start + (h[node.id] ?? 0) + config.nodePadding
            }
        }

        func relax(_ column: [CashflowNode], toward offsets: [Int: Double], incoming: Bool) {
            for node in column {
                let related = report.links.indices.filter { (incoming ? report.links[$0].target : report.links[$0].source) == node.id }
                let weight = related.reduce(0) { $0 + linkWidth(report.links[$1]) }
                guard weight > 0 else { continue }
                let center = related.reduce(0) { $0 + (offsets[$1] ?? 0) * linkWidth(report.links[$1]) } / weight
                y[node.id] = center - (h[node.id] ?? 0) / 2
            }
            resolve(column)
        }

        if columnCount > 2 {
            for index in 2..<columnCount {
                relax(columns[index], toward: outgoingOffsets(), incoming: true)
            }
        }
        if columnCount > 1, let first = columns.first, first.contains(where: { $0.kind == .source || $0.kind == .deficit }) {
            relax(first, toward: incomingOffsets(), incoming: false)
        }

        let sources = Set(report.links.map(\.source))
        let targets = Set(report.links.map(\.target))
        let frames = report.nodes.map { node in
            let root = !targets.contains(node.id)
            let sink = !sources.contains(node.id)
            return SankeyNodeFrame(
                id: node.id,
                column: columnIndex[node.kind.column] ?? 0,
                x: x[node.id] ?? 0,
                y: y[node.id] ?? 0,
                width: config.nodeWidth,
                height: h[node.id] ?? 0,
                labelSide: root && !sink ? .leading : .trailing
            )
        }

        let out = outgoingOffsets()
        let into = incomingOffsets()
        let paths = report.links.indices.compactMap { index -> SankeyLinkPath? in
            let link = report.links[index]
            guard let sx = x[link.source], let tx = x[link.target], let sy = out[index], let ty = into[index] else { return nil }
            return SankeyLinkPath(
                index: index,
                sourceX: sx + config.nodeWidth,
                sourceY: sy,
                targetX: tx,
                targetY: ty,
                width: linkWidth(link)
            )
        }

        return SankeyLayout(width: width, height: height, nodes: frames, links: paths)
    }
}
