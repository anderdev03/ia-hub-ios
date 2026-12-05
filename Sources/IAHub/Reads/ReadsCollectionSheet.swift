#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

/// Gestión manual de una colección: orden de los libros, quitar y añadir.
struct ReadsCollectionSheet: View {
    @ObservedObject var library: ReadsLibrary
    let collectionID: String
    let kind: BookKind
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    private var collection: BookCollection? { library.state.collection(id: collectionID) }

    private var members: [Book] {
        (collection?.bookIDs ?? []).compactMap { library.state.book(id: $0) }
    }

    private var others: [Book] {
        let ids = Set(collection?.bookIDs ?? [])
        return library.state.books
            .filter { !ids.contains($0.id) && library.available.contains($0.id) && $0.resolvedKind == kind }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Nombre") {
                    TextField("Nombre de la colección", text: $name)
                        .onSubmit { library.renameCollection(collectionID, to: name) }
                }
                Section {
                    if members.isEmpty {
                        Text("Sin libros. Añade alguno de abajo.").foregroundStyle(.secondary)
                    }
                    ForEach(members) { book in row(book) }
                        .onMove { offsets, destination in
                            library.moveBooks(in: collectionID, fromOffsets: Array(offsets), toOffset: destination)
                        }
                        .onDelete { offsets in
                            let ids = offsets.map { members[$0].id }
                            for id in ids { library.remove(id, from: collectionID) }
                        }
                } header: {
                    Text("En la colección · arrastra para ordenar")
                }
                if !others.isEmpty {
                    Section("Añadir") {
                        ForEach(others) { book in
                            Button {
                                Haptics.selection()
                                library.add(book.id, to: collectionID)
                            } label: {
                                HStack {
                                    row(book)
                                    Image(systemName: "plus.circle").foregroundStyle(Palette.accent)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(collection?.name ?? "Colección")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hecho") {
                        library.renameCollection(collectionID, to: name)
                        dismiss()
                    }
                }
            }
            .onAppear { name = collection?.name ?? "" }
        }
        .presentationDetents([.large])
    }

    private func row(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(book.title).lineLimit(2)
            if !book.author.isEmpty {
                Text(book.author).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
#endif
