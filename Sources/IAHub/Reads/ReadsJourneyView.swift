#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsJourneyView: View {
    @ObservedObject var library: ReadsLibrary
    @Binding var nextBookID: String
    let onOpen: (Book) -> Void

    private let cardWidth: CGFloat = 116
    @State private var currentID = ""

    var body: some View {
        let state = library.state
        let last = state.lastFinished
        let reading = state.readingBooks.filter { library.available.contains($0.id) }
        let current = reading.first ?? state.currentlyReading
        let next = state.books.first { $0.id == nextBookID && $0.status == .unread }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.swap")
                    .hubFont(\.footnote, weight: .semibold)
                Text("TU RECORRIDO")
                    .hubFont(\.caption, weight: .semibold)
                    .tracking(1.4)
            }
            .foregroundStyle(Palette.sage)
            HStack(alignment: .top, spacing: 18) {
                Spacer(minLength: 0)
                column("ÚLTIMA", book: last)
                if reading.count > 1 {
                    currentPager(reading)
                } else {
                    column("ACTUAL", book: current)
                }
                nextColumn(next)
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func column(_ label: String, book: Book?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            caption(label)
            if let book {
                Button {
                    Haptics.tap()
                    onOpen(book)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        BookCoverView(book: book, library: library)
                        title(book.title)
                    }
                }
                .buttonStyle(.plain)
            } else {
                emptySlot(text: "—")
                title(" ")
            }
        }
        .frame(maxWidth: cardWidth, alignment: .leading)
    }

    private func currentPager(_ books: [Book]) -> some View {
        let selected = books.contains { $0.id == currentID } ? currentID : (books.first?.id ?? "")
        return VStack(alignment: .leading, spacing: 6) {
            caption("ACTUAL")
            TabView(selection: Binding(get: { selected }, set: { currentID = $0 })) {
                ForEach(books) { book in
                    Button {
                        Haptics.tap()
                        onOpen(book)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            BookCoverView(book: book, library: library)
                            title(book.title)
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.plain)
                    .tag(book.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: cardWidth * 1.5 + 34)
            HStack(spacing: 5) {
                ForEach(books) { book in
                    Circle()
                        .fill(book.id == selected ? Palette.accent : Palette.soft)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: cardWidth, alignment: .leading)
    }

    private func nextColumn(_ book: Book?) -> some View {
        let candidates = library.state.unreadBooks
        return VStack(alignment: .leading, spacing: 6) {
            caption("PRÓXIMA")
            Menu {
                ForEach(candidates) { candidate in
                    Button(candidate.title) { nextBookID = candidate.id }
                }
                if book != nil {
                    Button("Quitar", role: .destructive) { nextBookID = "" }
                }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    if let book {
                        BookCoverView(book: book, library: library)
                        title(book.title)
                    } else {
                        emptySlot(text: "+")
                        title(candidates.isEmpty ? "Sin libros nuevos" : "Elegir libro")
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(candidates.isEmpty && book == nil)
        }
        .frame(maxWidth: cardWidth, alignment: .leading)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .hubFont(\.caption2, weight: .semibold)
            .tracking(1.2)
            .foregroundStyle(Palette.textTertiary)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .hubFont(\.caption2)
            .foregroundStyle(Palette.textSecondary)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func emptySlot(text: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Palette.glassBorder, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            Text(text)
                .hubFont(\.title, weight: .light)
                .foregroundStyle(Palette.textTertiary)
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
    }
}
#endif
