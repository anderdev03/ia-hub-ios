#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import GymKit

private func bodyPath(_ d: String) -> Path {
    var path = Path()
    for command in SVGPathParser.parse(d) {
        switch command {
        case let .move(x, y): path.move(to: CGPoint(x: x, y: y))
        case let .line(x, y): path.addLine(to: CGPoint(x: x, y: y))
        case let .curve(c1x, c1y, c2x, c2y, x, y):
            path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: c1x, y: c1y), control2: CGPoint(x: c2x, y: c2y))
        case .close: path.closeSubpath()
        }
    }
    return path
}

private func mirrored(_ path: Path) -> Path {
    path.applying(CGAffineTransform(scaleX: -1, y: 1).concatenating(CGAffineTransform(translationX: 600, y: 0)))
}

struct MuscleBodyMapView: View {
    let muscles: [MuscleVolumeItem]

    @State private var width: CGFloat = 0

    private static let calloutBreakpoint: CGFloat = 560

    private var callouts: Bool { width >= Self.calloutBreakpoint }

    var body: some View {
        let layout = BodyMap.layout(muscles)
        let showCallouts = callouts
        let viewWidth = showCallouts ? BodyMap.wideWidth : BodyMap.narrowWidth
        let viewX = showCallouts ? 0 : BodyMap.narrowX
        return VStack {
            Canvas { context, size in
                let scale = size.width / viewWidth
                var layer = context
                layer.scaleBy(x: scale, y: scale)
                layer.translateBy(x: -viewX, y: 0)
                drawFigures(&layer, layout: layout, showCallouts: showCallouts)
                if showCallouts {
                    for callout in layout.left { drawCallout(&layer, callout, side: .left) }
                    for callout in layout.right { drawCallout(&layer, callout, side: .right) }
                }
            }
            .aspectRatio(viewWidth / BodyMap.viewHeight, contentMode: .fit)
            .frame(maxHeight: showCallouts ? 620 : 460)
        }
        .frame(maxWidth: .infinity)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { width = proxy.size.width }
                    .onChange(of: proxy.size.width) { value in width = value }
            }
        )
        .accessibilityElement()
        .accessibilityLabel("Mapa de músculos con series, volumen y porcentaje por grupo")
        .accessibilityValue(muscles.prefix(5).map { "\($0.label), \($0.summary)" }.joined(separator: ". "))
    }

    private func drawFigures(_ context: inout GraphicsContext, layout: BodyLayout, showCallouts: Bool) {
        for view in [BodyView.front, BodyView.back] {
            var layer = context
            layer.translateBy(x: BodyMap.originX(view), y: 0)
            let head = Path(ellipseIn: CGRect(
                x: BodyMap.headCenterX - BodyMap.headRadiusX,
                y: BodyMap.headCenterY - BodyMap.headRadiusY,
                width: BodyMap.headRadiusX * 2,
                height: BodyMap.headRadiusY * 2
            ))
            layer.fill(head, with: .color(Palette.bg3))
            layer.stroke(head, with: .color(Palette.glassBorder), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            for d in BodyMap.body {
                let path = bodyPath(d)
                for shape in [path, mirrored(path)] {
                    layer.fill(shape, with: .color(Palette.bg3))
                    layer.stroke(shape, with: .color(Palette.glassBorder), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
                }
            }
        }
        for highlight in layout.highlights {
            var layer = context
            layer.translateBy(x: BodyMap.originX(highlight.view), y: 0)
            for d in highlight.paths {
                let path = bodyPath(d)
                for shape in [path, mirrored(path)] {
                    layer.fill(shape, with: .color(GymStyle.chart.opacity(highlight.opacity)))
                    layer.stroke(
                        shape,
                        with: .color(GymStyle.chart.opacity(min(1, highlight.opacity + 0.2))),
                        style: StrokeStyle(lineWidth: 0.8, lineJoin: .round)
                    )
                }
            }
        }
        let size: CGFloat = showCallouts ? Tokens.FontSize.mobile.micro : Tokens.FontSize.mobile.footnote
        for (view, label) in [(BodyView.front, "FRENTE"), (BodyView.back, "ESPALDA")] {
            let text = context.resolve(Text(label).font(.system(size: size)).foregroundColor(Palette.textTertiary))
            context.draw(text, at: CGPoint(x: BodyMap.originX(view) + 300, y: 530), anchor: .center)
        }
    }

    private enum Side { case left, right }

    private func drawCallout(_ context: inout GraphicsContext, _ callout: BodyCallout, side: Side) {
        let x = side == .left ? 0 : BodyMap.wideWidth - BodyMap.boxWidth
        let edge = side == .left ? BodyMap.boxWidth : BodyMap.wideWidth - BodyMap.boxWidth
        let centerY = callout.boxY + BodyMap.boxHeight / 2
        var line = Path()
        line.move(to: CGPoint(x: callout.anchorX, y: callout.anchorY))
        line.addLine(to: CGPoint(x: edge, y: centerY))
        context.stroke(line, with: .color(Palette.textTertiary.opacity(0.7)), lineWidth: 1)
        context.fill(
            Path(ellipseIn: CGRect(x: callout.anchorX - 2.5, y: callout.anchorY - 2.5, width: 5, height: 5)),
            with: .color(Palette.textPrimary)
        )
        let box = Path(roundedRect: CGRect(x: x, y: callout.boxY, width: BodyMap.boxWidth, height: BodyMap.boxHeight), cornerRadius: Tokens.Radius.sm)
        context.fill(box, with: .color(Palette.glassFill))
        context.stroke(box, with: .color(Palette.glassBorder), lineWidth: 1)
        let lines: [(String, CGFloat, Font.Weight, Color, CGFloat)] = [
            (callout.item.label, Tokens.FontSize.mobile.caption, .semibold, Palette.textPrimary, 15),
            ("\(callout.item.sets) series · \(MuscleFormat.percent(callout.item.percent)) %", Tokens.FontSize.mobile.caption2, .regular, Palette.textSecondary, 29),
            ("\(MuscleFormat.int(callout.item.volumeKg)) kg", Tokens.FontSize.mobile.caption2, .regular, Palette.textSecondary, 41),
        ]
        for (text, size, weight, color, offset) in lines {
            let resolved = context.resolve(Text(text).font(.system(size: size, weight: weight)).foregroundColor(color))
            context.draw(resolved, at: CGPoint(x: x + 10, y: callout.boxY + offset - 4), anchor: .leading)
        }
    }
}

struct GymMuscleSection: View {
    @ObservedObject var store: GymStore

    var body: some View {
        if let data = store.muscleVolume {
            if !data.muscles.isEmpty {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        CaptionLabel(text: "Mapa de músculos · series por grupo").padding(.horizontal, 4)
                        VStack(alignment: .leading, spacing: 12) {
                            MuscleBodyMapView(muscles: data.muscles)
                            Text("Cuanto más intenso el color, más series en el rango. Series por grupo, volumen en kg y % sobre el total de series.")
                                .font(.caption)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard()
                    }
                    FlatList(data.muscles) { item in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(item.label).hubFont(\.subhead, weight: .medium).lineLimit(1)
                                Spacer(minLength: 8)
                                Text(item.summary)
                                    .hubFont(\.caption, digits: true)
                                    .foregroundStyle(Palette.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            bar(data.barFraction(item))
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 10)
                    }
                }
            }
        } else if store.muscleVolumeFailed {
            EmptyNote(text: "No se pudo cargar el volumen por músculo. Desliza hacia abajo para reintentar.")
        } else {
            SkeletonCard(height: 320)
        }
    }

    private func bar(_ fraction: Double) -> some View {
        Capsule()
            .fill(Palette.bg3)
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(GymStyle.chart)
                        .frame(width: geo.size.width * fraction)
                }
            }
    }
}
#endif
