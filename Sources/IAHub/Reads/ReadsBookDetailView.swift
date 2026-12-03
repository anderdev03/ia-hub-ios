#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit
import ReadiumShared

private enum DateTarget: Identifiable {
    case start
    case finish

    var id: Int { self == .start ? 0 : 1 }
}

struct ReadsBookDetailView: View {
    let bookID: String
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sessions: ReadsSessions
    @ObservedObject var highlights: ReadsHighlights
    @ObservedObject var bookmarks: ReadsBookmarks
    let onRead: () -> Void
    let onClose: () -> Void

    @State private var editing: DateTarget?
    @State private var draft = Date()

    private var book: Book? { library.state.books.first { $0.id == bookID } }

    var body: some View {
        ZStack {
            HubBackground()
            if let book {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        statusStrip(book)
                        info(book)
                        rating(book)
                        highlightsSection
                        bookmarksSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 110)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom) { readButton(book) }
            } else {
                EmptyNote(text: "Este libro ya no está en la biblioteca.")
            }
        }
        .task(id: bookID) { await countPagesIfNeeded() }
        .sheet(item: $editing) { target in
            dateSheet(target)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .hubFont(\.body, weight: .light)
                    .frame(width: 40, height: 40)
                    .glassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Volver")
            Spacer()
        }
        .padding(.top, 8)
        .padding(.leading, ReadsLayout.windowControlsInset)
    }

    private func statusStrip(_ book: Book) -> some View {
        HStack(spacing: 0) {
            cell("ESTADO") {
                HStack(spacing: 6) {
                    Image(systemName: statusSymbol(book.status))
                    Text(statusText(book.status))
                }
                .hubFont(\.subhead, weight: .semibold)
                .foregroundStyle(statusColor(book.status))
            }
            divider
            cell("INICIO") {
                dateButton(book.startedAt, target: .start)
            }
            divider
            cell("FIN") {
                dateButton(book.finishedAt, target: .finish)
            }
            divider
            cell("TIEMPO") {
                Text(timeText(book))
                    .hubFont(\.subhead, weight: .semibold, digits: true)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.vertical, 6)
            }
        }
        .padding(.vertical, 12)
        .glassCard(radius: 20)
    }

    private func timeText(_ book: Book) -> String {
        let seconds = sessions.sessions.filter { $0.bookID == book.id }.reduce(0) { $0 + $1.seconds }
        return seconds > 0 ? ReadingStats.durationText(seconds: seconds) : "—"
    }

    private var divider: some View {
        Rectangle().fill(Palette.divider).frame(width: 1, height: 36)
    }

    private func cell<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 8) {
            Text(label)
                .hubFont(\.caption2, weight: .semibold)
                .tracking(1.2)
                .foregroundStyle(Palette.textTertiary)
            content()
        }
        .frame(maxWidth: .infinity)
    }

    private func dateButton(_ date: Date?, target: DateTarget) -> some View {
        Button {
            Haptics.selection()
            draft = date ?? Date()
            editing = target
        } label: {
            Text(date.map { $0.formatted(date: .numeric, time: .omitted) } ?? "—")
                .hubFont(\.subhead, weight: .semibold, digits: true)
                .foregroundStyle(date == nil ? Palette.textTertiary : Palette.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .softFill(radius: 10)
        }
        .buttonStyle(.plain)
    }

    private func info(_ book: Book) -> some View {
        HStack(alignment: .top, spacing: 16) {
            BookCoverView(book: book, library: library)
                .frame(width: 118)
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .hubFont(\.title3, design: .serif, italic: true)
                    .foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.leading)
                if !book.author.isEmpty {
                    Text(book.author)
                        .hubFont(\.subhead)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer(minLength: 8)
                ProgressBar(value: book.progress, tint: Palette.accent)
                    .frame(height: 8)
                HStack(spacing: 6) {
                    Text(book.percentText)
                        .hubFont(\.body, weight: .semibold, digits: true)
                        .foregroundStyle(Palette.accent)
                    Text(pagesText(book))
                        .hubFont(\.footnote, digits: true)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .glassCard(radius: 20)
    }

    private func pagesText(_ book: Book) -> String {
        guard let total = book.pageCount, total > 0 else { return "· calculando páginas…" }
        let page = book.status == .finished ? total : max(Int((book.progress * Double(total)).rounded()), 0)
        return "· pág. \(page) / \(total)"
    }

    private func rating(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Mi valoración")
                    .hubFont(\.headline, weight: .semibold)
                Spacer()
                Text(book.rating.map { ratingText($0) } ?? "Sin valorar")
                    .hubFont(ratingFont(book.rating), weight: .semibold, digits: true)
                    .foregroundStyle(book.rating == nil ? Palette.textTertiary : Palette.accent)
            }
            HStack(spacing: 10) {
                ForEach(0..<5, id: \.self) { index in
                    star(index, rating: book.rating ?? 0)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }

    private func ratingFont(_ rating: Int?) -> KeyPath<Tokens.FontSize, CGFloat> {
        rating == nil ? \Tokens.FontSize.subhead : \Tokens.FontSize.title3
    }

    private func swatch(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    private func ratingText(_ halves: Int) -> String {
        halves % 2 == 0 ? "\(halves / 2)" : "\(halves / 2),5"
    }

    private func star(_ index: Int, rating: Int) -> some View {
        let symbol = rating >= index * 2 + 2 ? "star.fill" : (rating == index * 2 + 1 ? "star.leadinghalf.filled" : "star")
        return Image(systemName: symbol)
            .font(.system(size: 34, weight: .regular))
            .foregroundStyle(rating > index * 2 ? Palette.accent : Palette.textTertiary)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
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

    private var bookHighlights: [Highlight] { highlights.items(for: bookID) }
    private var bookBookmarks: [Bookmark] { bookmarks.items(for: bookID) }

    @ViewBuilder
    private var highlightsSection: some View {
        let items = bookHighlights
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Subrayados", count: items.count)
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(swatch(item.color.hex(for: .dark)))
                            .frame(width: 10, height: 10)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.text)
                                .hubFont(\.subhead, design: .serif, italic: true)
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(4)
                            if !item.note.isEmpty {
                                Text(item.note)
                                    .hubFont(\.footnote)
                                    .foregroundStyle(Palette.textSecondary)
                                    .lineLimit(3)
                            }
                            if !item.chapter.isEmpty {
                                Text(item.chapter)
                                    .hubFont(\.caption2)
                                    .foregroundStyle(Palette.textTertiary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 20)
        }
    }

    @ViewBuilder
    private var bookmarksSection: some View {
        let items = bookBookmarks
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Marcadores", count: items.count)
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: "bookmark.fill")
                            .foregroundStyle(Palette.accent)
                        Text(item.name.isEmpty ? (item.summary.isEmpty ? "Marcador" : item.summary) : item.name)
                            .hubFont(\.subhead)
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Text(PercentFormat.text(item.percentage))
                            .hubFont(\.footnote, digits: true)
                            .foregroundStyle(Palette.textTertiary)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 20)
        }
    }

    private func sectionTitle(_ title: String, count: Int) -> some View {
        HStack {
            Text(title).hubFont(\.headline, weight: .semibold)
            Spacer()
            Text("\(count)")
                .hubFont(\.subhead, weight: .semibold, digits: true)
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func readButton(_ book: Book) -> some View {
        Button {
            Haptics.tap()
            onRead()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "book")
                Text(readTitle(book.status))
            }
            .hubFont(\.body, weight: .semibold)
            .foregroundStyle(Palette.onAccentFill)
            .frame(maxWidth: 520)
            .frame(height: 54)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(Palette.accentFill))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .padding(.top, 6)
    }

    private func dateSheet(_ target: DateTarget) -> some View {
        VStack(spacing: 14) {
            Text(target == .start ? "Fecha de inicio" : "Fecha de fin")
                .hubFont(\.headline, weight: .semibold)
                .padding(.top, 18)
            DatePicker("", selection: $draft, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding(.horizontal, 12)
            HStack(spacing: 12) {
                Button("Quitar fecha", role: .destructive) { save(target, nil) }
                    .buttonStyle(.bordered)
                Button("Guardar") { save(target, draft) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.bottom, 18)
        }
        .presentationDetents([.medium, .large])
        .sheetSurface()
    }

    private func save(_ target: DateTarget, _ date: Date?) {
        guard let book else { editing = nil; return }
        switch target {
        case .start: library.setDates(bookID, started: date, finished: book.finishedAt)
        case .finish: library.setDates(bookID, started: book.startedAt, finished: date)
        }
        editing = nil
    }

    private func countPagesIfNeeded() async {
        guard let book, book.pageCount == nil else { return }
        guard let opened = try? await ReadiumEngine.open(library.fileURL(for: book)) else { return }
        if case .success(let groups) = await opened.publication.positionsByReadingOrder() {
            let total = groups.reduce(0) { $0 + $1.count }
            if total > 0 { library.setPageCount(bookID, total) }
        }
    }

    private func statusText(_ status: ReadingStatus) -> String {
        switch status {
        case .unread: return "Sin empezar"
        case .reading: return "Leyendo"
        case .finished: return "Terminado"
        }
    }

    private func statusSymbol(_ status: ReadingStatus) -> String {
        switch status {
        case .unread: return "book.closed"
        case .reading: return "book"
        case .finished: return "checkmark.circle"
        }
    }

    private func statusColor(_ status: ReadingStatus) -> Color {
        switch status {
        case .unread: return Palette.textSecondary
        case .reading: return Palette.accent
        case .finished: return Palette.sage
        }
    }

    private func readTitle(_ status: ReadingStatus) -> String {
        switch status {
        case .unread: return "Empezar a leer"
        case .reading: return "Seguir leyendo"
        case .finished: return "Volver a leer"
        }
    }
}
#endif
