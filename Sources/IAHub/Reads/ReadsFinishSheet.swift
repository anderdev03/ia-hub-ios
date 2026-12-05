#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import HubDesign
import ReadsKit

struct FinishHandlers {
    var onLibrary: () -> Void = {}
    var onNext: (Book) -> Void = { _ in }
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ReadsFinishSheet: View {
    let bookID: String
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sessions: ReadsSessions
    @ObservedObject var sync: ReadsSync
    let handlers: FinishHandlers
    let onContinue: () -> Void

    @State private var cover: UIImage?
    @State private var finishedDate = Date()
    @State private var review = ""
    @State private var appeared = false
    @State private var committed = false
    @State private var shareImage: UIImage?
    @State private var sharing = false

    private var book: Book? { library.state.book(id: bookID) }

    var body: some View {
        ScrollView {
            if let book {
                VStack(spacing: 18) {
                    header(book)
                    summaryTiles(book)
                    ratingBlock(book)
                    dateRow
                    reviewField
                    actions(book)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .sheetSurface()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(false)
        .task {
            cover = await library.cover(for: bookID)
            review = book?.review ?? ""
            if let existing = book?.finishedAt { finishedDate = existing }
            Haptics.success()
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { appeared = true }
        }
        .onDisappear { saveReview() }
        .sheet(isPresented: $sharing) {
            if let shareImage { ActivityView(items: [shareImage]) }
        }
    }

    private func header(_ book: Book) -> some View {
        VStack(spacing: 12) {
            Group {
                if let cover {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    Palette.bg2
                }
            }
            .frame(width: 120, height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
            .scaleEffect(appeared ? 1 : 0.7)
            .opacity(appeared ? 1 : 0)
            Text(book.resolvedKind == .comic ? "Has terminado el cómic" : "Has terminado el libro")
                .hubFont(\.caption, weight: .semibold)
                .tracking(1.2)
                .foregroundStyle(Palette.accent)
            Text(book.title)
                .hubFont(\.title3, design: .serif, italic: true)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.textPrimary)
            if !book.author.isEmpty {
                Text(book.author)
                    .hubFont(\.subhead)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func summaryTiles(_ book: Book) -> some View {
        let data = BookFinish.summary(book: book, sessions: sessions.all)
        var tiles: [(String, String)] = []
        if data.totalSeconds > 0 { tiles.append(("Tiempo leído", ReadingStats.durationText(seconds: data.totalSeconds))) }
        if let days = data.calendarDays { tiles.append(("Duración", days == 1 ? "1 día" : "\(days) días")) }
        if data.readingDays > 0 { tiles.append(("Días leyendo", "\(data.readingDays)")) }
        if data.longestSeconds > 0 { tiles.append(("Sesión más larga", ReadingStats.durationText(seconds: data.longestSeconds))) }
        if let pages = book.pageCount, pages > 0 { tiles.append(("Páginas", "\(pages)")) }
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { index, tile in
                VStack(alignment: .leading, spacing: 4) {
                    Text(tile.0)
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                    Text(tile.1)
                        .hubFont(\.subhead, weight: .semibold, digits: true)
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .softFill(radius: 14)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 14)
                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.08 * Double(index)), value: appeared)
            }
        }
    }

    private func ratingBlock(_ book: Book) -> some View {
        VStack(spacing: 8) {
            Text("MI VALORACIÓN")
                .hubFont(\.caption2, weight: .semibold)
                .tracking(1.2)
                .foregroundStyle(Palette.textTertiary)
            HStack(spacing: 6) {
                ForEach(0..<5, id: \.self) { index in star(index, rating: book.rating ?? 0) }
            }
            Text(book.rating.map { "\(ratingText($0)) de 5" } ?? "Toca una estrella; la mitad izquierda es media")
                .hubFont(\.footnote, weight: book.rating == nil ? .regular : .semibold, digits: true)
                .foregroundStyle(book.rating == nil ? Palette.textTertiary : Palette.accent)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .glassCard(radius: 20)
    }

    private func ratingText(_ halves: Int) -> String {
        halves % 2 == 0 ? "\(halves / 2)" : "\(halves / 2),5"
    }

    private func star(_ index: Int, rating: Int) -> some View {
        let symbol = rating >= index * 2 + 2 ? "star.fill" : (rating == index * 2 + 1 ? "star.leadinghalf.filled" : "star")
        return Image(systemName: symbol)
            .font(.system(size: 30, weight: .regular))
            .foregroundStyle(rating > index * 2 ? Palette.accent : Palette.textTertiary)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
            .scaleEffect(rating > index * 2 ? 1 : 0.92)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: rating)
            .gesture(
                DragGesture(minimumDistance: 0).onEnded { value in
                    let half = value.location.x < 20 ? index * 2 + 1 : index * 2 + 2
                    Haptics.selection()
                    library.setRating(bookID, rating == half ? nil : half)
                }
            )
            .accessibilityLabel("Estrella \(index + 1)")
            .accessibilityAddTraits(.isButton)
    }

    private var dateRow: some View {
        HStack {
            Text("Fecha de fin")
                .hubFont(\.subhead)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            DatePicker("", selection: $finishedDate, in: ...Date(), displayedComponents: .date)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "es_ES"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .softFill(radius: 14)
    }

    private var reviewField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("RESEÑA CORTA")
                .hubFont(\.caption2, weight: .semibold)
                .tracking(1.2)
                .foregroundStyle(Palette.textTertiary)
            TextField("Una línea sobre lo que te ha parecido", text: $review, axis: .vertical)
                .lineLimit(2...4)
                .hubFont(\.subhead)
                .padding(12)
                .softFill(radius: 14)
            Text("Se guarda en este dispositivo.")
                .hubFont(\.caption2)
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actions(_ book: Book) -> some View {
        let next = library.state.nextBook(after: bookID, available: library.available)
        return VStack(spacing: 10) {
            if let next {
                primary("Leer el siguiente", subtitle: next.title, symbol: "arrow.right") {
                    commit()
                    handlers.onNext(next)
                }
            }
            button(committed ? "Terminado" : "Marcar como terminado", symbol: committed ? "checkmark.circle.fill" : "checkmark.circle", prominent: next == nil && !committed) {
                commit()
            }
            .disabled(committed)
            button("Ir a la biblioteca", symbol: "books.vertical", prominent: false) {
                commit()
                handlers.onLibrary()
            }
            button("Compartir tarjeta", symbol: "square.and.arrow.up", prominent: false) { share(book) }
            Button("Seguir leyendo") {
                saveReview()
                onContinue()
            }
            .hubFont(\.subhead)
            .foregroundStyle(Palette.textSecondary)
            .padding(.top, 4)
        }
    }

    private func primary(_ title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).hubFont(\.subhead, weight: .semibold)
                    Text(subtitle).hubFont(\.caption2).lineLimit(1).opacity(0.8)
                }
                Spacer()
                Image(systemName: symbol)
            }
            .foregroundStyle(Palette.onAccentFill)
            .padding(.horizontal, 18)
            .frame(height: 54)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(Palette.accentFill))
        }
        .buttonStyle(.plain)
    }

    private func button(_ title: String, symbol: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                Text(title).hubFont(\.subhead, weight: .semibold)
            }
            .foregroundStyle(prominent ? Palette.onAccentFill : Palette.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Capsule().fill(prominent ? Palette.accentFill : Palette.soft))
        }
        .buttonStyle(.plain)
    }

    private func saveReview() {
        guard let book, (book.review ?? "") != review.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        library.setReview(bookID, review)
    }

    private func commit() {
        guard !committed, let book else { return }
        committed = true
        library.setFinished(bookID, true)
        library.setDates(bookID, started: book.startedAt ?? finishedDate, finished: finishedDate)
        saveReview()
        library.flush()
        Task { await sync.pushStatus(book: book, file: library.fileURL(for: book), finished: true) }
    }

    @MainActor
    private func share(_ book: Book) {
        let card = ShareCard(book: book, cover: cover)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 2
        shareImage = renderer.uiImage
        sharing = shareImage != nil
    }
}

private struct ShareCard: View {
    let book: Book
    let cover: UIImage?

    var body: some View {
        VStack(spacing: 22) {
            Group {
                if let cover {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    Color(white: 0.2)
                }
            }
            .frame(width: 260, height: 390)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
            VStack(spacing: 6) {
                Text(book.title)
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                if !book.author.isEmpty {
                    Text(book.author).font(.system(size: 16)).opacity(0.7)
                }
            }
            if let rating = book.rating {
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { index in
                        Image(systemName: rating >= index * 2 + 2 ? "star.fill" : (rating == index * 2 + 1 ? "star.leadinghalf.filled" : "star"))
                            .font(.system(size: 26))
                    }
                }
            }
            if let review = book.review, !review.isEmpty {
                Text("“\(review)”")
                    .font(.system(size: 16, design: .serif).italic())
                    .multilineTextAlignment(.center)
                    .opacity(0.85)
            }
            Text("I&A Reads")
                .font(.system(size: 13, weight: .semibold))
                .tracking(2)
                .opacity(0.5)
        }
        .foregroundStyle(.white)
        .padding(36)
        .frame(width: 420)
        .background(LinearGradient(colors: [Color(white: 0.12), Color(white: 0.04)], startPoint: .top, endPoint: .bottom))
    }
}
#endif
