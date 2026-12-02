#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import UIKit
import FinanceKit

enum CashflowColors {
    static func color(_ tone: CashflowTone) -> Color {
        switch tone {
        case .custom(let hex): return Color(hexString: hex) ?? Palette.textSecondary
        case .income: return FinanceStyle.income
        case .expense: return FinanceStyle.expense
        case .deficit: return Palette.textTertiary
        case .savings: return Palette.accent
        case .neutral: return Palette.textSecondary
        case .chart(let index): return Palette.chart[index % Palette.chart.count]
        }
    }

    static func color(_ node: CashflowNode) -> Color {
        color(Cashflow.tone(node))
    }
}

struct WidthProbe: View {
    let onChange: (CGFloat) -> Void

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 0)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { onChange(geo.size.width) }
                        .onChange(of: geo.size.width) { value in onChange(value) }
                }
            )
            .accessibilityHidden(true)
    }
}

final class CashflowScrollBox: @unchecked Sendable {
    var x: Double = 0
}

private struct CarouselOffsetKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) { value = nextValue() }
}

@available(iOS 17.0, *)
private struct CarouselSnap: ScrollTargetBehavior {
    let carousel: SankeyCarousel

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = carousel.target(from: context.originalTarget.rect.minX, predicted: target.rect.minX)
    }
}

private extension View {
    @ViewBuilder
    func carouselSnap(_ carousel: SankeyCarousel) -> some View {
        if #available(iOS 17.0, *) {
            self.scrollTargetBehavior(CarouselSnap(carousel: carousel))
        } else {
            self
        }
    }
}

struct CanvasTouches: UIViewRepresentable {
    let onTap: (CGPoint) -> Void
    let onLongPress: (CGPoint) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap, onLongPress: onLongPress)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        let long = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.longPress(_:)))
        long.minimumPressDuration = 0.35
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(long)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.onLongPress = onLongPress
    }

    @MainActor
    final class Coordinator: NSObject {
        var onTap: (CGPoint) -> Void
        var onLongPress: (CGPoint) -> Void

        init(onTap: @escaping (CGPoint) -> Void, onLongPress: @escaping (CGPoint) -> Void) {
            self.onTap = onTap
            self.onLongPress = onLongPress
        }

        @objc func tap(_ recognizer: UITapGestureRecognizer) {
            onTap(recognizer.location(in: recognizer.view))
        }

        @objc func longPress(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began else { return }
            onLongPress(recognizer.location(in: recognizer.view))
        }
    }
}

struct SankeyCanvas: View {
    let report: CashflowReport
    let layout: SankeyLayout
    let focus: CashflowFocus?
    let hidden: Bool
    let zoomable: Bool

    var body: some View {
        let painter = SankeyPainter(report: report, layout: layout, focus: focus, hidden: hidden, zoomable: zoomable)
        Canvas { context, _ in
            painter.draw(in: &context)
        }
        .frame(width: layout.width, height: layout.height)
    }
}

struct SankeyPainter {
    let report: CashflowReport
    let layout: SankeyLayout
    let focus: CashflowFocus?
    let hidden: Bool
    let zoomable: Bool

    func draw(in context: inout GraphicsContext, skipBar: String? = nil, cutoff: Double? = nil, opacity: Double = 1) {
        guard opacity > 0.001 else { return }
        let activeLinks = Cashflow.focusedLinks(report.links, focus: focus)
        let activeNodes = Cashflow.focusedNodes(report.links, active: activeLinks, focus: focus)
        var canvas = context
        canvas.opacity = context.opacity * opacity
        if let cutoff {
            let visible = CGRect(x: -10_000, y: -10_000, width: CGFloat(cutoff) + 10_000, height: 20_000)
            canvas.clip(to: Path(visible))
        }
        for link in layout.links {
            let on = activeLinks?.contains(link.index) ?? true
            let alpha: Double = activeLinks == nil ? 0.32 : (on ? 0.6 : 0.08)
            let color = CashflowColors.color(Cashflow.linkTone(report.links[link.index], in: report))
            var path = Path()
            path.move(to: CGPoint(x: link.sourceX, y: link.sourceY))
            path.addCurve(
                to: CGPoint(x: link.targetX, y: link.targetY),
                control1: CGPoint(x: link.controlX, y: link.sourceY),
                control2: CGPoint(x: link.controlX, y: link.targetY)
            )
            canvas.stroke(path, with: .color(color.opacity(alpha)), lineWidth: max(link.width, 1))
        }
        for frame in layout.nodes {
            guard let node = report.node(frame.id) else { continue }
            var layer = canvas
            let dim: Double = (activeNodes?.contains(node.id) ?? true) ? 1 : 0.35
            layer.opacity = canvas.opacity * dim
            drawNode(node, frame: frame, bar: node.id != skipBar, in: &layer)
        }
    }

    private func nameText(_ node: CashflowNode, tint: Color?) -> Text {
        let strong = node.kind != .category
        let name = Text(Cashflow.clip(node.name))
            .font(Tokens.Typography.font(\Tokens.FontSize.footnote).weight(strong ? .semibold : .medium))
            .foregroundColor(tint ?? Palette.textPrimary)
        guard node.zoom != nil, zoomable else { return name }
        return name + Text(" ›").font(Tokens.Typography.font(\Tokens.FontSize.footnote)).foregroundColor(tint ?? Palette.textTertiary)
    }

    private func detailText(_ node: CashflowNode, tint: Color?) -> Text {
        let amount = hidden ? "••••" : Cashflow.formatAmount(node.value)
        return Text(amount)
            .font(Tokens.Typography.font(\Tokens.FontSize.caption).weight(.semibold).monospacedDigit())
            .foregroundColor(tint ?? Palette.textSecondary)
            + Text("  " + Cashflow.formatPct(node.pct))
            .font(Tokens.Typography.font(\Tokens.FontSize.caption2).monospacedDigit())
            .foregroundColor(tint ?? Palette.textTertiary)
    }

    private func drawNode(_ node: CashflowNode, frame: SankeyNodeFrame, bar showBar: Bool, in context: inout GraphicsContext) {
        let leading: Bool = frame.labelSide == .leading
        let tx: CGFloat = CGFloat(leading ? frame.x - 8 : frame.maxX + 8)
        let cy: CGFloat = CGFloat(frame.midY)
        let anchor: UnitPoint = leading ? .trailing : .leading
        let name = context.resolve(nameText(node, tint: nil))
        let detail = context.resolve(detailText(node, tint: nil))
        if !leading && !frame.isSink {
            let limit = CGSize(width: 400, height: 40)
            let nameWidth: CGFloat = name.measure(in: limit).width
            let detailWidth: CGFloat = detail.measure(in: limit).width
            let width: CGFloat = max(nameWidth, detailWidth) + 10
            let pill = CGRect(x: tx - 4, y: cy - 20, width: width, height: 39)
            context.fill(Path(roundedRect: pill, cornerRadius: Tokens.Radius.xs), with: .color(Palette.bg0.opacity(0.82)))
        }
        if showBar {
            let barHeight: Double = max(frame.height, 2)
            let bar = CGRect(x: frame.x, y: frame.y, width: frame.width, height: barHeight)
            context.fill(Path(roundedRect: bar, cornerRadius: Tokens.Radius.xxs), with: .color(CashflowColors.color(node)))
        }
        let nameHalo = context.resolve(nameText(node, tint: Palette.bg0))
        let detailHalo = context.resolve(detailText(node, tint: Palette.bg0))
        drawLine(name, halo: nameHalo, x: tx, y: cy - 8, anchor: anchor, in: &context)
        drawLine(detail, halo: detailHalo, x: tx, y: cy + 9, anchor: anchor, in: &context)
    }

    private static let ring: [CGSize] = [
        CGSize(width: -2.5, height: 0), CGSize(width: 2.5, height: 0),
        CGSize(width: 0, height: -2.5), CGSize(width: 0, height: 2.5),
        CGSize(width: -1.8, height: -1.8), CGSize(width: 1.8, height: -1.8),
        CGSize(width: -1.8, height: 1.8), CGSize(width: 1.8, height: 1.8),
    ]

    private func drawLine(
        _ text: GraphicsContext.ResolvedText,
        halo: GraphicsContext.ResolvedText,
        x: CGFloat,
        y: CGFloat,
        anchor: UnitPoint,
        in context: inout GraphicsContext
    ) {
        for offset in Self.ring {
            context.draw(halo, at: CGPoint(x: x + offset.width, y: y + offset.height), anchor: anchor)
        }
        context.draw(text, at: CGPoint(x: x, y: y), anchor: anchor)
    }
}

struct CashflowSankeyView: View {
    let report: CashflowReport
    let hidden: Bool
    var highlight: String?
    var scroll = CashflowScrollBox()
    var onZoom: ((CashflowNode, MorphRect) -> Void)?
    var onOpen: ((CashflowNode) -> Void)?

    @State private var boxWidth: CGFloat = 0
    @State private var focus: CashflowFocus?
    @State private var tip: CashflowNode?
    @State private var slide = 0

    private static let space = "cashflow-carousel"

    var body: some View {
        let height = SankeyConfig.height(for: report)
        let carousel = SankeyCarousel.make(boxWidth: Double(boxWidth), columns: report.columnSizes.count)
        VStack(spacing: 0) {
            WidthProbe { value in if value != boxWidth { boxWidth = value } }
            ScrollViewReader { proxy in
                VStack(spacing: 12) {
                    if boxWidth > 0 {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: height)
                            .overlay(alignment: .topLeading) { stage(height: height, carousel: carousel) }
                    } else {
                        Color.clear.frame(height: height)
                    }
                    if let carousel { dots(carousel, proxy: proxy) }
                }
            }
        }
        .onAppear { if let highlight { focus = .node(highlight) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Flujo del dinero")
        .accessibilityValue(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        report.nodes
            .map { (node: CashflowNode) -> String in
                let amount: String = hidden ? "oculto" : Cashflow.formatAmount(node.value)
                return node.name + ", " + amount + ", " + Cashflow.formatPct(node.pct)
            }
            .joined(separator: "; ")
    }

    @ViewBuilder
    private func stage(height: Double, carousel: SankeyCarousel?) -> some View {
        let width = carousel?.width ?? Double(boxWidth)
        let layout = SankeyLayout.make(report, width: width, height: height, config: SankeyConfig(margin: carousel == nil ? .desktop : .mobile))
        ZStack(alignment: .topLeading) {
            if let carousel {
                ScrollView(.horizontal, showsIndicators: false) {
                    plot(layout, carousel: carousel)
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(key: CarouselOffsetKey.self, value: -Double(geo.frame(in: .named(Self.space)).minX))
                            }
                        )
                        .overlay(alignment: .topLeading) { markers(carousel) }
                }
                .coordinateSpace(name: Self.space)
                .carouselSnap(carousel)
                .onPreferenceChange(CarouselOffsetKey.self) { value in
                    scroll.x = value
                    let index = carousel.nearest(to: value)
                    if index != slide { slide = index }
                    if tip != nil { tip = nil }
                }
            } else {
                plot(layout, carousel: nil)
                    .frame(width: boxWidth, height: height, alignment: .topLeading)
                    .clipped()
                    .onAppear { scroll.x = 0 }
            }
            if let tip, let frame = layout.node(tip.id) {
                tipView(tip, frame: frame, carousel: carousel)
            }
        }
        .frame(width: boxWidth, height: height, alignment: .topLeading)
    }

    private func plot(_ layout: SankeyLayout, carousel: SankeyCarousel?) -> some View {
        SankeyCanvas(report: report, layout: layout, focus: focus, hidden: hidden, zoomable: onZoom != nil)
            .overlay(
                CanvasTouches(
                    onTap: { handleTap($0, layout: layout, carousel: carousel) },
                    onLongPress: { handleLongPress($0, layout: layout) }
                )
            )
    }

    private func markers(_ carousel: SankeyCarousel) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(carousel.offsets.indices, id: \.self) { index in
                HStack(spacing: 0) {
                    Color.clear.frame(width: carousel.offsets[index], height: 1)
                    Color.clear.frame(width: 1, height: 1).id("cashflow-slide-\(index)")
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func dots(_ carousel: SankeyCarousel, proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 6) {
            ForEach(carousel.offsets.indices, id: \.self) { index in
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("cashflow-slide-\(index)", anchor: .leading) }
                } label: {
                    Capsule()
                        .fill(index == slide ? Palette.textSecondary : Palette.textTertiary.opacity(0.35))
                        .frame(width: index == slide ? 14 : 6, height: 6)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Columna \(index + 1) de \(carousel.offsets.count)")
            }
        }
        .animation(.easeInOut(duration: 0.3), value: slide)
        .frame(maxWidth: .infinity)
    }

    private func labelWidth(_ frame: SankeyNodeFrame) -> Double {
        guard let node = report.node(frame.id) else { return 0 }
        let amount: String = hidden ? "••••" : Cashflow.formatAmount(node.value)
        let nameWidth: Double = Double(Cashflow.clip(node.name).count) * 7.8
        let amountWidth: Double = Double(amount.count) * 7.4
        let pctWidth: Double = Double(Cashflow.formatPct(node.pct).count) * 6.2
        return max(nameWidth, amountWidth + pctWidth + 14)
    }

    private func target(at point: CGPoint, layout: SankeyLayout) -> CashflowFocus? {
        layout.hit(x: Double(point.x), y: Double(point.y), slop: 10, labelWidth: labelWidth)
    }

    private func handleTap(_ point: CGPoint, layout: SankeyLayout, carousel: SankeyCarousel?) {
        guard let hit = target(at: point, layout: layout) else {
            focus = nil
            tip = nil
            return
        }
        switch hit {
        case .node(let id):
            guard let node = report.node(id) else { return }
            if node.zoom != nil, let onZoom, let frame = layout.node(id) {
                Haptics.tap()
                tip = nil
                focus = .node(id)
                let offset: Double = carousel == nil ? 0 : scroll.x
                onZoom(node, MorphRect(frame, shift: offset))
                return
            }
            if node.canOpen, let onOpen {
                Haptics.tap()
                focus = .node(id)
                onOpen(node)
                return
            }
            Haptics.selection()
            let next = Cashflow.toggle(focus, with: hit)
            focus = next
            tip = next == nil ? nil : node
        case .link:
            Haptics.selection()
            focus = Cashflow.toggle(focus, with: hit)
            tip = nil
        }
    }

    private func handleLongPress(_ point: CGPoint, layout: SankeyLayout) {
        guard case .node(let id) = target(at: point, layout: layout), let node = report.node(id) else { return }
        Haptics.tap()
        focus = .node(id)
        tip = node
    }

    private func tipView(_ node: CashflowNode, frame: SankeyNodeFrame, carousel: SankeyCarousel?) -> some View {
        let box: Double = Double(boxWidth)
        let shift: Double = carousel == nil ? 0 : scroll.x
        let x: Double = frame.x - shift
        let center: Double = x + frame.width / 2
        var align: HorizontalAlignment = .center
        var left: Double = center
        if center > box * 0.62 {
            align = .trailing
            left = x - 8
        } else if center < box * 0.38 {
            align = .leading
            left = x + frame.width + 8
        }
        let below: Bool = frame.y < 96
        let top: Double = below ? frame.maxY + 8 : frame.y - 8
        let anchor: Double = align == .trailing ? 1 : (align == .center ? 0.5 : 0)
        return CashflowTip(node: node, share: report.share(of: node.id), hidden: hidden, hint: hint(node))
            .fixedSize()
            .alignmentGuide(.leading) { (d: ViewDimensions) -> CGFloat in d.width * anchor }
            .alignmentGuide(.top) { (d: ViewDimensions) -> CGFloat in below ? 0 : d.height }
            .offset(x: left, y: top)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private func hint(_ node: CashflowNode) -> String? {
        if node.zoom != nil, onZoom != nil { return "Toca para hacer zoom" }
        if node.canOpen, onOpen != nil { return "Toca para ver los movimientos" }
        return nil
    }
}

struct CashflowTip: View {
    let node: CashflowNode
    let share: (pct: Double, parent: String)?
    let hidden: Bool
    let hint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(node.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)
            Text("\(Money.format(node.value, hidden: hidden)) · \(Cashflow.formatPct(node.pct)) del total")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Palette.textSecondary)
            if let share {
                Text("\(Cashflow.formatPct(share.pct)) de \(share.parent)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Palette.textSecondary)
            }
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.top, 4)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous)
                .fill(Palette.glassFill)
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous).stroke(Palette.glassBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        )
    }
}
#endif
