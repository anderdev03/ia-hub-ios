#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

extension View {
    func coverTone() -> some View {
        saturation(0.58)
    }
}

struct RemoteCoverView: View {
    let document: String
    @ObservedObject var library: ReadsLibrary
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .coverTone()
                } else {
                    Image(systemName: "book.closed")
                        .font(.system(size: 14, weight: .light))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .clipped()
            .task(id: "\(document)-\(library.remoteCoverVersion)") { image = await library.remoteCover(for: document) }
    }
}

struct BookCoverView: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    @State private var image: UIImage?

    var body: some View {
        Color.clear
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .overlay {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .coverTone()
            } else {
                placeholder
            }
        }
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
