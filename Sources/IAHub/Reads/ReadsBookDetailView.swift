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
        }
        .padding(.vertical, 12)
        .glassCard(radius: 20)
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Mi valoración")
                    .hubFont(\.headline, weight: .semibold)
                Spacer()
                if let value = book.rating {
                    Text("\(value)")
                        .hubFont(\.title2, weight: .semibold, digits: true)
                        .foregroundStyle(Palette.accent)
                    Text("/ 10")
                        .hubFont(\.subhead)
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    Text("Sin valorar")
                        .hubFont(\.subhead)
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0...10, id: \.self) { value in
                        ratingChip(value, selected: book.rating == value)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }

    private func ratingChip(_ value: Int, selected: Bool) -> some View {
        Button {
            Haptics.selection()
            library.setRating(bookID, selected ? nil : value)
        } label: {
            Text("\(value)")
                .hubFont(\.subhead, weight: .semibold, digits: true)
                .foregroundStyle(selected ? Palette.onAccentFill : Palette.textPrimary)
                .frame(width: 42, height: 42)
                .background(Circle().fill(selected ? Palette.accentFill : Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Valoración \(value)")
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
