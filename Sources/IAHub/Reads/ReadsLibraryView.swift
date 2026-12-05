#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UniformTypeIdentifiers
import HubDesign
import ReadsKit

struct ReadsLibraryView: View {
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sync: ReadsSync
    let refresh: () async -> Void
    let onOpen: (Book) -> Void
    let onClose: (() -> Void)?

    @State private var filter: LibraryFilter = .all
    @AppStorage("reads.library.kind") private var kindRaw = BookKind.book.rawValue
    @AppStorage("reads.library.sort") private var sortRaw = LibrarySort.recent.rawValue
    @AppStorage("reads.library.reversed") private var reversed = false
    @AppStorage("reads.library.group") private var groupRaw = LibraryGroup.none.rawValue
    @State private var query = ""
    @State private var showImporter = false
    @State private var newCollection = false
    @State private var collectionName = ""
    @State private var renaming: BookCollection?
    @State private var renameText = ""
    @State private var toDelete: Book?
    @State private var editing: Book?
    @State private var editTitle = ""
    @State private var editAuthor = ""
    @State private var managing: BookCollection?
    @State private var showMissingInfo = false

    private let columns = [GridItem(.adaptive(minimum: 108, maximum: 168), spacing: 16, alignment: .top)]

    var body: some View {
        ZStack {
            HubBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ReadsPageHeader(title: "Biblioteca", onClose: onClose) {
                        ReadsHeaderButton(symbol: "plus", label: "Importar EPUB o CBZ") { showImporter = true }
                    }
                    kindSwitch
                    searchField
                    chips
                    sortBar
                    content
                    remoteSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await refresh() }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [UTType(filenameExtension: "epub") ?? .data, UTType(filenameExtension: "cbz") ?? .data],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                Task { await library.importFiles(urls) }
            }
        }
        .alert("Nueva colección", isPresented: $newCollection) {
            TextField("Nombre", text: $collectionName)
            Button("Crear") {
                if let id = library.addCollection(collectionName, kind: kind) { filter = .collection(id) }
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
        .alert("Renombrar libro", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Título", text: $editTitle)
            TextField("Autor", text: $editAuthor)
            Button("Guardar") {
                if let editing { library.rename(editing.id, title: editTitle, author: editAuthor) }
                editing = nil
            }
            Button("Cancelar", role: .cancel) { editing = nil }
        } message: {
            Text("Solo cambia cómo se ve en la app. El archivo y la sincronización con el Kindle no se tocan.")
        }
        .sheet(item: $managing) { collection in
            ReadsCollectionSheet(library: library, collectionID: collection.id, kind: kind)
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
        .alert("Libro sin copia aquí", isPresented: $showMissingInfo) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text("Este libro está en el servidor porque lo has leído en otro dispositivo. Para tenerlo aquí, impórtalo con el botón + o cópialo a la carpeta Reads desde Archivos.")
        }
        .alert("Reads", isPresented: Binding(get: { library.notice != nil }, set: { if !$0 { library.notice = nil } })) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text(library.notice ?? "")
        }
    }

    private var kind: BookKind { BookKind(rawValue: kindRaw) ?? .book }

    private var kindSwitch: some View {
        HStack(spacing: 8) {
            ForEach(BookKind.allCases, id: \.self) { value in
                SoftChip(
                    title: "\(value.label) \(library.count(.all, kind: value))",
                    systemImage: value == .book ? "book" : "square.grid.2x2",
                    selected: kind == value
                ) {
                    Haptics.selection()
                    kindRaw = value.rawValue
                    filter = .all
                }
            }
            Spacer(minLength: 0)
        }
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
                ForEach(library.state.collections(for: kind)) { collection in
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
                        action("Libros, orden y quitar", "list.bullet") { managing = collection }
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
        SoftChip(title: "\(title) \(library.count(value, kind: kind))", selected: filter == value) { select(value) }
    }

    private func select(_ value: LibraryFilter) {
        Haptics.selection()
        filter = value
    }

    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .recent }
    private var group: LibraryGroup { LibraryGroup(rawValue: groupRaw) ?? .none }

    private var sortBar: some View {
        HStack {
            Text(countText)
                .hubFont(\.caption)
                .foregroundStyle(Palette.textTertiary)
            Spacer()
            Menu {
                Picker("Ordenar por", selection: $sortRaw) {
                    ForEach(LibrarySort.allCases, id: \.self) { Text($0.label).tag($0.rawValue) }
                }
                Toggle(isOn: $reversed) { Label("Invertir orden", systemImage: "arrow.up.arrow.down") }
                Picker("Agrupar por", selection: $groupRaw) {
                    ForEach(LibraryGroup.allCases, id: \.self) { Text($0.label).tag($0.rawValue) }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: group == .none ? "arrow.up.arrow.down" : "rectangle.3.group")
                        .hubFont(\.caption2, weight: .light)
                    Text(group == .none ? sort.label : "\(group.label) · \(sort.label)")
                        .hubFont(\.caption)
                    if reversed {
                        Image(systemName: "arrow.up").hubFont(\.caption2, weight: .medium)
                    }
                }
                .foregroundStyle(Palette.textSecondary)
            }
        }
    }

    private var visible: [Book] {
        library.books(filter: filter, sort: sort, query: query, reversed: reversed, kind: kind)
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
            let sections = library.state.sections(of: books, group: group, manualOrder: sort == .manual)
            VStack(alignment: .leading, spacing: 26) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 14) {
                        if group != .none { sectionHeader(section) }
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                            ForEach(section.books) { book in cell(book) }
                        }
                    }
                }
            }
        }
    }

    private func sectionHeader(_ section: LibrarySection) -> some View {
        HStack(spacing: 8) {
            Text(section.title)
                .hubFont(\.subhead, weight: .semibold)
                .foregroundStyle(Palette.textSecondary)
            Text("\(section.books.count)")
                .hubFont(\.caption2, weight: .medium, digits: true)
                .foregroundStyle(Palette.textTertiary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Palette.soft))
            Rectangle().fill(Palette.divider).frame(height: 1)
        }
    }

    private var remoteVisible: [RemoteDocument] {
        guard filter == .all, kind == .book else { return [] }
        let wanted = BookMatcher.normalize(query)
        guard !wanted.isEmpty else { return library.remoteOnly }
        return library.remoteOnly.filter {
            BookMatcher.normalize($0.title ?? $0.filename).contains(wanted) || BookMatcher.normalize($0.author).contains(wanted)
        }
    }

    @ViewBuilder
    private var remoteSection: some View {
        let items = remoteVisible
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "icloud.and.arrow.down")
                        .hubFont(\.subhead, weight: .light)
                    Text("Sin copia en este dispositivo")
                        .hubFont(\.subhead, weight: .semibold)
                    Spacer()
                    Text("\(items.count)")
                        .hubFont(\.subhead, weight: .semibold, digits: true)
                        .foregroundStyle(Palette.textTertiary)
                }
                .foregroundStyle(Palette.textSecondary)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                    ForEach(items, id: \.document) { item in remoteCell(item) }
                }
            }
            .padding(.top, 8)
        }
    }

    private func remoteCell(_ item: RemoteDocument) -> some View {
        let title = item.title ?? ((item.filename ?? "Libro") as NSString).deletingPathExtension
        return Button {
            Haptics.selection()
            showMissingInfo = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Palette.textTertiary.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .overlay {
                        Image(systemName: "book.closed")
                            .hubFont(\.title3, weight: .light)
                            .foregroundStyle(Palette.textTertiary)
                    }
                Text(title)
                    .hubFont(\.footnote, weight: .semibold)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Palette.textSecondary)
                if let author = item.author, !author.isEmpty {
                    Text(author)
                        .hubFont(\.caption2)
                        .lineLimit(1)
                        .foregroundStyle(Palette.textTertiary)
                }
                if item.percentage > 0 {
                    Text(PercentFormat.text(item.percentage) + " en \(item.device)")
                        .hubFont(\.caption2, digits: true)
                        .foregroundStyle(Palette.textTertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            if library.count(.all, kind: kind) == 0 {
                EmptyNote(text: kind == .comic
                    ? "No hay cómics todavía. Importa un CBZ o copia los archivos a la carpeta Reads de esta app en Archivos."
                    : "No hay libros todavía. Importa un EPUB o copia los archivos a la carpeta Reads de esta app en Archivos.")
                Button { showImporter = true } label: {
                    Text(kind == .comic ? "Importar CBZ" : "Importar EPUB")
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
        let shelves = library.state.collections(for: book.resolvedKind)
        if !shelves.isEmpty {
            Menu {
                ForEach(shelves) { collection in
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
        action("Renombrar", "pencil") {
            editTitle = book.title
            editAuthor = book.author
            editing = book
        }
        if book.status == .finished {
            action("Marcar como no leído", "arrow.uturn.backward") {
                library.resetReading(book.id)
                Task { await sync.pushStatus(book: book, file: library.fileURL(for: book), finished: nil) }
            }
        } else {
            action("Marcar como terminado", "checkmark.circle") {
                library.setFinished(book.id, true)
                Task { await sync.pushStatus(book: book, file: library.fileURL(for: book), finished: true) }
            }
            if book.status == .reading {
                action("Marcar como no leído", "arrow.uturn.backward") {
                    library.resetReading(book.id)
                }
            }
        }
        action("Borrar", "trash", role: .destructive) { toDelete = book }
    }

    private func action(_ title: String, _ symbol: String, role: ButtonRole? = nil, _ run: @escaping () -> Void) -> some View {
        Button(role: role, action: run) { Label(title, systemImage: symbol) }
    }
}
#endif
