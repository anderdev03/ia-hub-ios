#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsNowReadingWidget: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    let onOpen: () -> Void
    @State private var image: UIImage?

    private let height: CGFloat = 148
    private let radius: CGFloat = 24

    var body: some View {
        Button {
            Haptics.tap()
            onOpen()
        } label: {
            GeometryReader { proxy in
                let coverWidth = min(max(proxy.size.width * 0.38, 140), 280)
                ZStack(alignment: .leading) {
                    cover(width: coverWidth)
                    details
                        .padding(.leading, coverWidth + 4)
                        .padding(.trailing, 18)
                        .padding(.vertical, 16)
                }
                .frame(width: proxy.size.width, height: height, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
            .frame(height: height)
            .background(Color.clear.glassCard(radius: radius))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Leyendo ahora: \(book.title), \(book.percentText)")
        .task(id: book.id) { image = await library.cover(for: book.id) }
    }

    private func cover(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let image {
                let full = width * image.size.height / max(image.size.width, 1)
                if full >= height {
                    let top = min(max(full * 0.7 - height / 2, 0), full - height)
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: width, height: full)
                        .coverTone()
                        .offset(y: -top)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: height)
                        .coverTone()
                }
            } else {
                ZStack {
                    Palette.bg2
                    Image(systemName: "book.closed")
                        .hubFont(\.title, weight: .light)
                        .foregroundStyle(Palette.textTertiary)
                }
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .clipped()
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.3),
                    .init(color: .black.opacity(0.55), location: 0.6),
                    .init(color: .black.opacity(0.18), location: 0.85),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Leyendo ahora")
                .hubFont(\.caption2, weight: .semibold)
                .foregroundStyle(Palette.sage)
            Text(book.title)
                .hubFont(\.headline, design: .serif, italic: true)
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if !book.author.isEmpty {
                Text(book.author)
                    .hubFont(\.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            HStack(spacing: 10) {
                ProgressBar(value: book.progress, tint: Palette.accent)
                Text(book.percentText)
                    .hubFont(\.footnote, weight: .semibold, digits: true)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
