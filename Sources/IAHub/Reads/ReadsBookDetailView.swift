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

private extension View {
    @ViewBuilder
    func framedCard(_ framed: Bool) -> some View {
        if framed {
            self.glassCard(radius: 20)
        } else {
            self
        }
    }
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
    @State private var annotationTab = 0
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var book: Book? { library.state.books.first { $0.id == bookID } }

    var body: some View {
        ZStack {
            HubBackground()
            if let book {
                ScrollView {
                    VStack(spacing: 18) {
                        header
                        hero(book)
                        statusStrip(book)
                        rating(book)
                        annotations
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                    .frame(maxWidth: sizeClass == .regular ? 820 : 640)
                    .frame(maxWidth: .infinity)
                }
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
        let state = cell("ESTADO") {
            HStack(spacing: 6) {
                Image(systemName: statusSymbol(book.status))
                Text(statusText(book.status))
            }
            .hubFont(\.footnote, weight: .semibold)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(statusColor(book.status))
        }
        let start = cell("INICIO") { dateButton(book.startedAt, target: .start) }
        let finish = cell("FIN") { dateButton(book.finishedAt, target: .finish) }
        let time = cell("TIEMPO") {
            Text(timeText(book))
                .hubFont(\.footnote, weight: .semibold, digits: true)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(Palette.textPrimary)
                .padding(.vertical, 6)
        }
        return Group {
            if sizeClass == .regular {
                HStack(spacing: 0) {
                    state
                    divider
                    start
                    divider
                    finish
                    divider
                    time
                }
            } else {
                VStack(spacing: 10) {
                    HStack(spacing: 0) {
                        state
                        divider
                        time
                    }
                    Hairline().padding(.horizontal, 16)
                    HStack(spacing: 0) {
                        start
                        divider
                        finish
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .glassCard(radius: 20)
    }

    private func timeText(_ book: Book) -> String {
        let seconds = sessions.all.filter { $0.bookID == book.id }.reduce(0) { $0 + $1.seconds }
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
                .hubFont(\.footnote, weight: .semibold, digits: true)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(date == nil ? Palette.textTertiary : Palette.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .softFill(radius: 10)
        }
        .buttonStyle(.plain)
    }

    private func hero(_ book: Book) -> some View {
        VStack(spacing: 14) {
            BookCoverView(book: book, library: library)
                .frame(width: 168)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            VStack(spacing: 4) {
                Text(book.title)
                    .hubFont(\.title3, design: .serif, italic: true)
                    .foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.center)
                if !book.author.isEmpty {
                    Text(book.author)
                        .hubFont(\.subhead)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            VStack(spacing: 6) {
                ProgressBar(value: book.progress, tint: Palette.accent)
                    .frame(width: 220, height: 6)
                HStack(spacing: 6) {
                    Text(book.percentText)
                        .hubFont(\.footnote, weight: .semibold, digits: true)
                        .foregroundStyle(Palette.accent)
                    Text(pagesText(book))
                        .hubFont(\.footnote, digits: true)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            readButton(book)
        }
        .frame(maxWidth: .infinity)
    }

    private func pagesText(_ book: Book) -> String {
        guard let total = book.pageCount, total > 0 else { return "· calculando páginas…" }
        let page = book.status == .finished ? total : max(Int((book.progress * Double(total)).rounded()), 0)
        return "· pág. \(page) / \(total)"
    }

    private func rating(_ book: Book) -> some View {
        VStack(spacing: 8) {
            Text("MI VALORACIÓN")
                .hubFont(\.caption2, weight: .semibold)
                .tracking(1.2)
                .foregroundStyle(Palette.textTertiary)
            HStack(spacing: 6) {
                ForEach(0..<5, id: \.self) { index in
                    star(index, rating: book.rating ?? 0)
                }
            }
            Text(book.rating.map { "\(ratingText($0)) de 5" } ?? "Toca una estrella; la mitad izquierda es media")
                .hubFont(\.footnote, weight: book.rating == nil ? .regular : .semibold, digits: true)
                .foregroundStyle(book.rating == nil ? Palette.textTertiary : Palette.accent)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .glassCard(radius: 20)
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
            .font(.system(size: 28, weight: .regular))
            .foregroundStyle(rating > index * 2 ? Palette.accent : Palette.textTertiary)
            .frame(width: 38, height: 38)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onEnded { value in
                    let half = value.location.x < 19 ? index * 2 + 1 : index * 2 + 2
                    Haptics.selection()
                    library.setRating(bookID, rating == half ? nil : half)
                }
            )
            .accessibilityLabel("Estrella \(index + 1)")
            .accessibilityAddTraits(.isButton)
    }

    @AppStorage("reads.annotations.reversed") private var annotationsReversed = false

    private var bookHighlights: [Highlight] {
        let items = highlights.items(for: bookID)
        return annotationsReversed ? Array(items.reversed()) : items
    }

    private var bookBookmarks: [Bookmark] {
        let items = bookmarks.items(for: bookID)
        return annotationsReversed ? Array(items.reversed()) : items
    }

    private var reverseButton: some View {
        Button {
            Haptics.selection()
            annotationsReversed.toggle()
        } label: {
            Image(systemName: annotationsReversed ? "arrow.up" : "arrow.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 26, height: 22)
                .background(Capsule().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(annotationsReversed ? "Orden: del final al principio" : "Orden: del principio al final")
    }

    @ViewBuilder
    private var annotations: some View {
        if !bookHighlights.isEmpty || !bookBookmarks.isEmpty {
            if sizeClass == .regular {
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(annotationsReversed ? "Del final al principio" : "Del principio al final")
                            .hubFont(\.caption2)
                            .foregroundStyle(Palette.textTertiary)
                        reverseButton
                    }
                    HStack(alignment: .top, spacing: 14) {
                        highlightsCard(framed: true)
                        bookmarksCard(framed: true)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    HStack(spacing: 4) {
                        annotationTabButton("Subrayados", count: bookHighlights.count, tag: 0)
                        annotationTabButton("Marcadores", count: bookBookmarks.count, tag: 1)
                    }
                    .padding(3)
                    .background(Capsule().fill(Palette.soft))
                    HStack {
                        Spacer()
                        Text(annotationsReversed ? "Del final al principio" : "Del principio al final")
                            .hubFont(\.caption2)
                            .foregroundStyle(Palette.textTertiary)
                        reverseButton
                    }
                    if annotationTab == 0 {
                        highlightsCard(framed: false)
                    } else {
                        bookmarksCard(framed: false)
                    }
                }
                .padding(16)
                .glassCard(radius: 20)
            }
        }
    }

    private func highlightsCard(framed: Bool) -> some View {
        let items = bookHighlights
        return VStack(alignment: .leading, spacing: 12) {
            if framed { sectionTitle("Subrayados", count: items.count) }
            if items.isEmpty { emptyLine("Sin subrayados") }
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
        .padding(framed ? 16 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .framedCard(framed)
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .hubFont(\.footnote)
            .foregroundStyle(Palette.textTertiary)
    }

    private func bookmarksCard(framed: Bool) -> some View {
        let items = bookBookmarks
        return VStack(alignment: .leading, spacing: 12) {
            if framed { sectionTitle("Marcadores", count: items.count) }
            if items.isEmpty { emptyLine("Sin marcadores") }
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
        .padding(framed ? 16 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .framedCard(framed)
    }

    private func sectionTitle(_ title: String, count: Int) -> some View {
        HStack {
            Text(title).hubFont(\.headline, weight: .semibold)
            Spacer()
            countBadge(count)
        }
    }

    private func countBadge(_ count: Int) -> some View {
        Text("\(count)")
            .hubFont(\.caption2, weight: .medium, digits: true)
            .foregroundStyle(Palette.textTertiary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Palette.soft))
    }

    private func annotationTabButton(_ title: String, count: Int, tag: Int) -> some View {
        let selected = annotationTab == tag
        return Button {
            Haptics.selection()
            annotationTab = tag
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .hubFont(\.subhead, weight: selected ? .semibold : .medium)
                    .foregroundStyle(selected ? Palette.textPrimary : Palette.textSecondary)
                Text("\(count)")
                    .hubFont(\.caption2, weight: .medium, digits: true)
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(selected ? Palette.bg2 : Color.clear))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Capsule().fill(selected ? Palette.accent.opacity(0.18) : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(count)")
        .accessibilityAddTraits(selected ? .isSelected : [])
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
            .hubFont(\.subhead, weight: .semibold)
            .foregroundStyle(Palette.onAccentFill)
            .padding(.horizontal, 26)
            .frame(height: 44)
            .background(Capsule().fill(Palette.accentFill))
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func dateSheet(_ target: DateTarget) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(target == .start ? "Fecha de inicio" : "Fecha de fin")
                    .hubFont(\.headline, weight: .semibold)
                    .padding(.top, 24)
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
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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
