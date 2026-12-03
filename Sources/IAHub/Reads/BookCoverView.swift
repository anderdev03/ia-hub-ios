#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

extension View {
    func coverTone() -> some View {
        saturation(0.78)
    }
}

struct BookCoverView: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .coverTone()
            } else {
                placeholder
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Palette.glassBorder, lineWidth: 1)
        )
        .task(id: book.id) { image = await library.cover(for: book.id) }
    }

    private var placeholder: some View {
        ZStack {
            Palette.bg2
            VStack(spacing: 6) {
                Text(book.title)
                    .hubFont(\.footnote, design: .serif, italic: true)
                    .multilineTextAlignment(.center)
                    .lineLimit(5)
                    .foregroundStyle(Palette.textSecondary)
                if !book.author.isEmpty {
                    Text(book.author)
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(2)
                }
            }
            .padding(10)
        }
    }
}
#endif
