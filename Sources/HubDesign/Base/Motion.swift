#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1

    public init() {}

    public func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { proxy in
                    LinearGradient(
                        colors: [Color.clear, Palette.textPrimary.opacity(0.08), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: proxy.size.width * 0.6)
                    .offset(x: phase * proxy.size.width)
                }
                .allowsHitTesting(false)
            )
            .clipped()
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1.4 }
            }
    }
}

public struct SkeletonCard: View {
    let height: CGFloat

    public init(height: CGFloat) {
        self.height = height
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.surface, style: .continuous)
            .fill(Palette.soft)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .modifier(ShimmerModifier())
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.surface, style: .continuous))
    }
}

public struct StaggerIn: ViewModifier {
    let index: Int
    @State private var shown = false

    public init(index: Int) {
        self.index = index
    }

    public func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 10)
            .onAppear {
                withAnimation(.easeOut(duration: 0.45).delay(Double(index) * 0.06)) { shown = true }
            }
    }
}

extension View {
    public func staggerIn(_ index: Int) -> some View {
        modifier(StaggerIn(index: index))
    }
}
public struct RevealOnAppear: ViewModifier {
    public enum Axis { case horizontal, vertical }

    let axis: Axis
    @State private var progress: CGFloat = 0

    public init(axis: Axis) {
        self.axis = axis
    }

    public func body(content: Content) -> some View {
        content
            .mask(
                Rectangle()
                    .scaleEffect(
                        x: axis == .horizontal ? progress : 1,
                        y: axis == .vertical ? progress : 1,
                        anchor: axis == .horizontal ? .leading : .bottom
                    )
            )
            .onAppear {
                withAnimation(.easeOut(duration: 1.0).delay(0.1)) { progress = 1 }
            }
    }
}

extension View {
    public func revealOnAppear(_ axis: RevealOnAppear.Axis = .horizontal) -> some View {
        modifier(RevealOnAppear(axis: axis))
    }
}
#endif
