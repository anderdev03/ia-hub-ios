#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import UIKit
import ImageIO
import GymKit

private enum FigureShape {
    case line(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
    case ellipse(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
    case rect(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
    case poly([CGPoint])
    case torso(CGFloat)
}

private func mirror(_ shapes: [FigureShape], _ cx: CGFloat) -> [FigureShape] {
    shapes.map { shape in
        switch shape {
        case let .line(x1, y1, x2, y2, w): return .line(2 * cx - x1, y1, 2 * cx - x2, y2, w)
        case let .ellipse(x, y, rx, ry, r): return .ellipse(2 * cx - x, y, rx, ry, -r)
        default: return shape
        }
    }
}

private func shift(_ shapes: [FigureShape], _ dx: CGFloat) -> [FigureShape] {
    shapes.map { shape in
        switch shape {
        case let .line(x1, y1, x2, y2, w): return .line(x1 + dx, y1, x2 + dx, y2, w)
        case let .ellipse(x, y, rx, ry, r): return .ellipse(x + dx, y, rx, ry, r)
        case let .rect(x, y, w, h, rx): return .rect(x + dx, y, w, h, rx)
        case let .poly(points): return .poly(points.map { CGPoint(x: $0.x + dx, y: $0.y) })
        case .torso: return .torso(dx)
        }
    }
}

private func pair(_ left: [FigureShape], _ cx: CGFloat) -> [FigureShape] {
    left + mirror(left, cx)
}

private enum FigureData {
    static let bodyFront: [FigureShape] =
        [.ellipse(50, 15, 9, 10, 0), .rect(45, 23, 10, 9, 3), .torso(0), .ellipse(50, 106, 17, 9, 0)]
        + pair([.line(25, 41, 21, 70, 10), .line(20, 75, 16, 98, 7.5), .line(42, 110, 41, 148, 15), .line(41, 154, 41, 198, 11)], 50)

    static let bodyBack: [FigureShape] = shift(bodyFront, 100)

    static let front: [String: [FigureShape]] = [
        "shoulders": pair([.ellipse(28, 41, 6, 7, 0)], 50),
        "chest": pair([.ellipse(41, 49, 9, 7.5, 0)], 50),
        "biceps": pair([.line(25, 48, 22, 67, 8)], 50),
        "forearms": pair([.line(20, 76, 17, 96, 7)], 50),
        "abs": [.rect(42, 60, 16, 32, 6)],
        "quads": pair([.line(43, 112, 42, 146, 14)], 50),
        "adductors": pair([.line(47.5, 112, 46.5, 136, 4.5)], 50),
        "abductors": pair([.line(35, 104, 35.5, 124, 5)], 50),
        "calves": pair([.line(41, 156, 41, 196, 9)], 50),
        "traps": [.poly([CGPoint(x: 44, y: 31), CGPoint(x: 56, y: 31), CGPoint(x: 62, y: 39), CGPoint(x: 38, y: 39)])],
        "neck": [.rect(45, 23, 10, 9, 3)],
    ]

    static let back: [String: [FigureShape]] = [
        "traps": [.poly([CGPoint(x: 150, y: 29), CGPoint(x: 139, y: 40), CGPoint(x: 150, y: 62), CGPoint(x: 161, y: 40)])],
        "shoulders": pair([.ellipse(128, 41, 6, 7, 0)], 150),
        "lats": pair([.ellipse(141, 66, 8, 15, -10)], 150),
        "midback": [.rect(143, 46, 14, 14, 4)],
        "lowerback": [.rect(143, 78, 14, 16, 4)],
        "triceps": pair([.line(125, 48, 122, 67, 8)], 150),
        "forearms": pair([.line(120, 76, 117, 96, 7)], 150),
        "glutes": pair([.ellipse(141, 105, 9, 8, 0)], 150),
        "hamstrings": pair([.line(143, 116, 142, 148, 14)], 150),
        "calves": pair([.line(141, 156, 141, 196, 10)], 150),
        "neck": [.rect(145, 23, 10, 9, 3)],
    ]
}

struct MuscleFigureView: View {
    let muscles: [String]
    let category: String?

    private var active: [String] { MuscleMap.regions(muscles: muscles, category: category) }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 200, size.height / 212)
            let dx = (size.width - 200 * scale) / 2
            let dy = (size.height - 212 * scale) / 2
            var layer = context
            layer.translateBy(x: dx, y: dy)
            layer.scaleBy(x: scale, y: scale)
            let base = Palette.textTertiary.opacity(0.26)
            let hot = Palette.rose.opacity(0.9)
            for shape in FigureData.bodyFront + FigureData.bodyBack { draw(shape, in: &layer, color: base) }
            for name in active {
                for shape in FigureData.front[name] ?? [] { draw(shape, in: &layer, color: hot) }
                for shape in FigureData.back[name] ?? [] { draw(shape, in: &layer, color: hot) }
            }
        }
        .accessibilityHidden(true)
    }

    private func torso(_ dx: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 27 + dx, y: 36))
        p.addQuadCurve(to: CGPoint(x: 73 + dx, y: 36), control: CGPoint(x: 50 + dx, y: 28))
        p.addLine(to: CGPoint(x: 68 + dx, y: 72))
        p.addQuadCurve(to: CGPoint(x: 65 + dx, y: 104), control: CGPoint(x: 66 + dx, y: 90))
        p.addLine(to: CGPoint(x: 35 + dx, y: 104))
        p.addQuadCurve(to: CGPoint(x: 32 + dx, y: 72), control: CGPoint(x: 34 + dx, y: 90))
        p.closeSubpath()
        return p
    }

    private func draw(_ shape: FigureShape, in context: inout GraphicsContext, color: Color) {
        switch shape {
        case let .line(x1, y1, x2, y2, w):
            var path = Path()
            path.move(to: CGPoint(x: x1, y: y1))
            path.addLine(to: CGPoint(x: x2, y: y2))
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round))
        case let .ellipse(cx, cy, rx, ry, rot):
            var path = Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
            path = path.applying(CGAffineTransform(rotationAngle: rot * .pi / 180).concatenating(CGAffineTransform(translationX: cx, y: cy)))
            context.fill(path, with: .color(color))
        case let .rect(x, y, w, h, rx):
            context.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: rx), with: .color(color))
        case let .poly(points):
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            context.fill(path, with: .color(color))
        case let .torso(dx):
            context.fill(torso(dx), with: .color(color))
        }
    }
}

enum GifCache {
    private static let cache = NSCache<NSURL, UIImage>()

    static func image(for url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }
    static func store(_ image: UIImage, for url: URL) { cache.setObject(image, forKey: url as NSURL) }

    static func decode(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return UIImage(data: data) }
        var frames: [UIImage] = []
        var total: Double = 0
        for index in 0..<count {
            guard let cg = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cg))
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            total += max(delay, 0.04)
        }
        return UIImage.animatedImage(with: frames, duration: max(total, 0.2))
    }
}

struct GifImage: UIViewRepresentable {
    let url: URL
    let onFailure: () -> Void

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if let cached = GifCache.image(for: url) {
            view.image = cached
            return
        }
        let target = url
        let failure = onFailure
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: target), let image = GifCache.decode(data) else {
                failure()
                return
            }
            GifCache.store(image, for: target)
            await MainActor.run { view.image = image }
        }
    }
}

struct ExerciseImageView: View {
    let urls: [String]
    let muscles: [String]
    let category: String?
    var thumb = false

    @State private var failed = false

    private var first: String? { urls.first }

    var body: some View {
        Group {
            if let first, !failed {
                if ExerciseImage.isGif(first) {
                    ZStack {
                        Color.white
                        if thumb {
                            AsyncImage(url: URL(string: ExerciseImage.thumb(first))) { phase in
                                switch phase {
                                case .success(let image): image.resizable().scaledToFit()
                                case .failure: Color.clear.onAppear { failed = true }
                                default: Color.clear
                                }
                            }
                        } else if let url = URL(string: first) {
                            GifImage(url: url) { failed = true }
                        }
                    }
                } else {
                    AsyncImage(url: URL(string: first)) { phase in
                        switch phase {
                        case .success(let image): image.resizable().scaledToFit()
                        case .failure: Color.clear.onAppear { failed = true }
                        default: Color.clear
                        }
                    }
                    .background(Palette.soft)
                }
            } else {
                MuscleFigureView(muscles: muscles, category: category)
                    .padding(4)
                    .background(Palette.soft)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous))
    }
}
#endif
