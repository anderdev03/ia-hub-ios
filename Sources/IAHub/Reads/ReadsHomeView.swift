#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UniformTypeIdentifiers
import HubDesign
import ReadsKit

enum ReadsHomeSheet: Identifiable {
    case settings
    case stats

    var id: Int { self == .settings ? 0 : 1 }
}

struct ReadsHomeView: View {
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sync: ReadsSync
    @ObservedObject var sessions: ReadsSessions
    let onOpen: (Book) -> Void
    let onClose: () -> Void

    @State private var filter: LibraryFilter = .all
    @State private var sort: LibrarySort = .recent
    @State private var query = ""
    @State private var showImporter = false
    @State private var sheet: ReadsHomeSheet?
    @State private var newCollection = false
    @State private var collectionName = ""
    @State private var renaming: BookCollection?
    @State private var renameText = ""
    @State private var toDelete: Book?
    @AppStorage("reads.nextBook") private var nextBookID = ""
    @State private var serverStreak = 0

    private let columns = [GridItem(.adaptive(minimum: 108, maximum: 168), spacing: 16, alignment: .top)]

    var body: some View {
        ZStack {
            HubBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    ReadsWeekGoalCard(sessions: sessions)
                    nowReading
                    journey
                    softDivider
                    searchField
                    chips
                    sortBar
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .refreshable {
                await library.scan()
                await library.syncProgress(using: sync)
                await loadStreak()
            }
        }
        .task {
            await library.scan()
            await library.syncProgress(using: sync)
            await loadStreak()
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [UTType(filenameExtension: "epub") ?? .data],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                Task { await library.importFiles(urls) }
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .settings:
                ReadsSettingsSheet(sync: sync)
            case .stats:
                ReadsStatsView(sessions: sessions, library: library, sync: sync)
            }
        }
        .alert("Nueva colección", isPresented: $newCollection) {
            TextField("Nombre", text: $collectionName)
            Button("Crear") {
                if let id = library.addCollection(collectionName) { filter = .collection(id) }
                collectionName = ""
            }
            Button("Cancelar", role: .cancel) { collectionName = "" }
        }
        .alert("Renombrar colección", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nombre", text: $renameText)
            Button("Guardar") {
                if let renaming { library.renameCollection(renaming.id, to: renameText) }
                renaming = nil
            }
            Button("Cancelar", role: .cancel) { renaming = nil }
        }
        .alert("¿Borrar el libro?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
            Button("Borrar", role: .destructive) {
                if let toDelete { library.delete(toDelete) }
                toDelete = nil
            }
            Button("Cancelar", role: .cancel) { toDelete = nil }
        } message: {
            Text("Se elimina el archivo de la carpeta Reads. El progreso en el servidor no se toca.")
        }
        .alert("Reads", isPresented: Binding(get: { library.notice != nil }, set: { if !$0 { library.notice = nil } })) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text(library.notice ?? "")
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            fullHeader
            compactHeader
        }
        .padding(.top, 8)
        .padding(.leading, ReadsLayout.windowControlsInset)
    }

    private var backButton: some View {
        Button(action: onClose) {
            Image(systemName: "chevron.left")
                .hubFont(\.body, weight: .light)
                .frame(width: 40, height: 40)
                .glassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Volver al hub")
    }

    private var fullHeader: some View {
        HStack(spacing: 12) {
            backButton
            Text("Reads").pageTitleStyle()
            Spacer(minLength: 8)
            streakChip
            headerButton("plus", label: "Importar EPUB") { showImporter = true }
            headerButton("chart.bar", label: "Estadísticas") { sheet = .stats }
            headerButton("gearshape", label: "Ajustes") { sheet = .settings }
        }
    }

    private var compactHeader: some View {
        HStack(spacing: 10) {
            backButton
            Text("Reads").pageTitleStyle().lineLimit(1)
            Spacer(minLength: 4)
            streakChip
            Menu {
                Button { showImporter = true } label: { Label("Importar EPUB", systemImage: "plus") }
                Button { sheet = .stats } label: { Label("Estadísticas", systemImage: "chart.bar") }
                Button { sheet = .settings } label: { Label("Ajustes", systemImage: "gearshape") }
            } label: {
                Image(systemName: "ellipsis")
                    .hubFont(\.body, weight: .light)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 40, height: 40)
                    .glassCapsule(interactive: true)
            }
            .accessibilityLabel("Más opciones")
        }
    }

    private var streakChip: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame")
                .hubFont(\.subhead, weight: .light)
            Text("\(streak)")
                .hubFont(\.subhead, weight: .semibold, digits: true)
        }
        .foregroundStyle(streak > 0 ? Palette.orange : Palette.textTertiary)
        .padding(.horizontal, 12)
        .frame(height: 40)
        .glassCapsule()
        .accessibilityLabel("Racha de \(streak) \(streak == 1 ? "día" : "días")")
    }

    private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .hubFont(\.body, weight: .light)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 40, height: 40)
                .glassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var nowReading: some View {
        if let book = library.state.currentlyReading, library.available.contains(book.id) {
            ReadsNowReadingWidget(book: book, library: library) { onOpen(book) }
        }
    }

    private var softDivider: some View {
        Rectangle()
            .fill(Palette.divider.opacity(0.6))
            .frame(height: 1)
            .padding(.horizontal, 24)
            .padding(.vertical, 2)
    }

    @ViewBuilder
    private var journey: some View {
        if !library.state.books.isEmpty, library.state.currentlyReading != nil || library.state.lastFinished != nil || !library.state.unreadBooks.isEmpty {
            ReadsJourneyView(library: library, nextBookID: $nextBookID, onOpen: onOpen)
        }
    }

    private var streak: Int {
        let calendar = Calendar.current
        let local = ReadingStats.summary(sessions: sessions.sessions, now: Date(), calendar: calendar).currentStreak
        return max(local, serverStreak)
    }

    private func loadStreak() async {
        guard sync.isConfigured, let client = sync.client(), let overview = try? await client.fetchStatsOverview() else { return }
        serverStreak = overview.currentStreak
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .hubFont(\.subhead, weight: .light)
                .foregroundStyle(Palette.textTertiary)
            TextField("Buscar por título o autor", text: $query)
                .hubFont(\.subhead)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .softFill(radius: 12)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Todos", .all)
                chip("Leyendo", .status(.reading))
                chip("Sin empezar", .status(.unread))
                chip("Terminados", .status(.finished))
                ForEach(library.state.collections) { collection in
                    SoftChip(
                        title: collection.name,
                        systemImage: "folder",
                        selected: filter == .collection(collection.id)
                    ) { select(.collection(collection.id)) }
                    .contextMenu {
                        action("Renombrar", "pencil") {
                            renameText = collection.name
                            renaming = collection
                        }
                        action("Borrar colección", "trash", role: .destructive) {
                            if filter == .collection(collection.id) { filter = .all }
                            library.deleteCollection(collection.id)
                        }
                    }
                }
                SoftChip(title: "Colección", systemImage: "plus") { newCollection = true }
            }
        }
    }

    private func chip(_ title: String, _ value: LibraryFilter) -> some View {
        SoftChip(title: "\(title) \(library.count(value))", selected: filter == value) { select(value) }
    }

    private func select(_ value: LibraryFilter) {
        Haptics.selection()
        filter = value
    }

    private var sortBar: some View {
        HStack {
            Text(countText)
                .hubFont(\.caption)
                .foregroundStyle(Palette.textTertiary)
            Spacer()
            Menu {
                Picker("Ordenar por", selection: $sort) {
                    ForEach(LibrarySort.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down").hubFont(\.caption2, weight: .light)
                    Text(sort.label).hubFont(\.caption)
                }
                .foregroundStyle(Palette.textSecondary)
            }
        }
    }

    private var visible: [Book] {
        library.books(filter: filter, sort: sort, query: query)
    }

    private var countText: String {
        let count = visible.count
        return count == 1 ? "1 libro" : "\(count) libros"
    }

    @ViewBuilder
    private var content: some View {
        let books = visible
        if books.isEmpty {
            emptyState
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                ForEach(books) { book in cell(book) }
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            if library.state.books.isEmpty {
                EmptyNote(text: "No hay libros todavía. Importa un EPUB o copia los archivos a la carpeta Reads de esta app en Archivos.")
                Button { showImporter = true } label: {
                    Text("Importar EPUB")
                        .hubFont(\.subhead, weight: .semibold)
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            } else {
                EmptyNote(text: "Ningún libro coincide con el filtro.")
            }
        }
        .padding(.top, 24)
    }

    private func cell(_ book: Book) -> some View {
        Button {
            Haptics.tap()
            onOpen(book)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                BookCoverView(book: book, library: library)
                Text(book.title)
                    .hubFont(\.footnote, weight: .semibold)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Palette.textPrimary)
                if !book.author.isEmpty {
                    Text(book.author)
                        .hubFont(\.caption2)
                        .lineLimit(1)
                        .foregroundStyle(Palette.textTertiary)
                }
                progressLine(book)
            }
        }
        .buttonStyle(.plain)
        .contextMenu { menu(for: book) }
    }

    @ViewBuilder
    private func progressLine(_ book: Book) -> some View {
        switch book.status {
        case .unread:
            Text("Nuevo").hubFont(\.caption2, weight: .semibold).foregroundStyle(Palette.sage)
        case .reading:
            HStack(spacing: 6) {
                ProgressBar(value: book.progress, tint: Palette.accent)
                Text(book.percentText).hubFont(\.caption2, digits: true).foregroundStyle(Palette.textSecondary)
            }
        case .finished:
            HStack(spacing: 4) {
                Image(systemName: "checkmark").hubFont(\.caption2, weight: .semibold)
                Text("Terminado").hubFont(\.caption2, weight: .semibold)
            }
            .foregroundStyle(Palette.sage)
        }
    }

    @ViewBuilder
    private func menu(for book: Book) -> some View {
        if !library.state.collections.isEmpty {
            Menu {
                ForEach(library.state.collections) { collection in
                    Button {
                        library.toggle(book.id, in: collection.id)
                    } label: {
                        if library.state.isBook(book.id, in: collection.id) {
                            Label(collection.name, systemImage: "checkmark")
                        } else {
                            Text(collection.name)
                        }
                    }
                }
            } label: {
                Label("Colecciones", systemImage: "folder")
            }
        }
        if book.status == .finished {
            action("Marcar como no leído", "arrow.uturn.backward") {
                library.setFinished(book.id, false)
                Task { await sync.pushStatus(book: book, file: library.fileURL(for: book), finished: nil) }
            }
        } else {
            action("Marcar como terminado", "checkmark.circle") {
                library.setFinished(book.id, true)
                Task { await sync.pushStatus(book: book, file: library.fileURL(for: book), finished: true) }
            }
        }
        action("Borrar", "trash", role: .destructive) { toDelete = book }
    }

    private func action(_ title: String, _ symbol: String, role: ButtonRole? = nil, _ run: @escaping () -> Void) -> some View {
        Button(role: role, action: run) { Label(title, systemImage: symbol) }
    }
}
#endif
