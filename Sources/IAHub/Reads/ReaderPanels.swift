#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct TocItem: Identifiable {
    let id: Int
    let title: String
    let level: Int
}

struct SearchHit: Identifiable {
    let id: Int
    let chapter: String
    let before: String
    let match: String
    let after: String
}

struct BookmarkRow: Identifiable {
    let id: String
    let title: String
    let detail: String
}

enum ReaderListTab: Hashable {
    case toc
    case bookmarks
}

@MainActor
final class ReaderTocModel: ObservableObject {
    @Published var items: [TocItem] = []
    @Published var loading = true
    @Published var tab: ReaderListTab = .toc
    @Published var bookmarks: [BookmarkRow] = []
    var onSelect: (Int) -> Void = { _ in }
    var onSelectBookmark: (String) -> Void = { _ in }
    var onDeleteBookmark: (String) -> Void = { _ in }
}

@MainActor
final class ReaderSearchModel: ObservableObject {
    @Published var query = ""
    @Published var hits: [SearchHit] = []
    @Published var searching = false
    @Published var searched = false
    var onSearch: (String) -> Void = { _ in }
    var onSelect: (Int) -> Void = { _ in }
}

struct ReaderTocContent: View {
    @ObservedObject var model: ReaderTocModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SoftSegmented(
                options: [(key: ReaderListTab.toc, label: "Índice"), (key: ReaderListTab.bookmarks, label: "Marcadores")],
                selection: $model.tab
            )
            if model.tab == .toc {
                tocList
            } else {
                bookmarkList
            }
        }
    }

    @ViewBuilder
    private var tocList: some View {
        if model.loading {
            note("Cargando…")
        } else if model.items.isEmpty {
            note("Este libro no tiene índice.")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.items) { item in
                        Button {
                            Haptics.selection()
                            model.onSelect(item.id)
                        } label: {
                            Text(item.title)
                                .hubFont(\.subhead, weight: item.level == 0 ? .semibold : .regular)
                                .foregroundStyle(item.level == 0 ? Palette.textPrimary : Palette.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .padding(.leading, CGFloat(min(item.level, 3)) * 16)
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Hairline()
                    }
                }
            }
            .frame(maxHeight: 340)
        }
    }

    @ViewBuilder
    private var bookmarkList: some View {
        if model.bookmarks.isEmpty {
            note("Aún no hay marcadores. Pulsa el icono de marcador de la barra de abajo.")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.bookmarks) { row in
                        HStack(spacing: 8) {
                            Button {
                                Haptics.selection()
                                model.onSelectBookmark(row.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.title)
                                        .hubFont(\.subhead)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Text(row.detail)
                                        .hubFont(\.caption2, digits: true)
                                        .foregroundStyle(Palette.textTertiary)
                                }
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Button {
                                Haptics.tap()
                                model.onDeleteBookmark(row.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .hubFont(\.caption, weight: .light)
                                    .foregroundStyle(Palette.textTertiary)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Borrar marcador")
                        }
                        Hairline()
                    }
                }
            }
            .frame(maxHeight: 340)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .hubFont(\.subhead)
            .foregroundStyle(Palette.textSecondary)
    }
}

struct ReaderNoteContent: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nota")
                .hubFont(\.headline, design: .serif, italic: true)
                .foregroundStyle(Palette.sage)
            ScrollView {
                Text(text)
                    .hubFont(\.subhead)
                    .foregroundStyle(Palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 260)
        }
    }
}

struct ReaderSearchContent: View {
    @ObservedObject var model: ReaderSearchModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .hubFont(\.subhead, weight: .light)
                    .foregroundStyle(Palette.textTertiary)
                TextField("Buscar en el libro", text: $model.query)
                    .hubFont(\.subhead)
                    .focused($focused)
                    .submitLabel(.search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { model.onSearch(model.query) }
                if model.searching {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .softFill(radius: 12)
            if model.hits.isEmpty {
                if model.searched && !model.searching {
                    Text("Sin resultados.")
                        .hubFont(\.subhead)
                        .foregroundStyle(Palette.textSecondary)
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(model.hits) { hit in
                            Button {
                                Haptics.selection()
                                focused = false
                                model.onSelect(hit.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    if !hit.chapter.isEmpty {
                                        Text(hit.chapter)
                                            .hubFont(\.caption2)
                                            .foregroundStyle(Palette.textTertiary)
                                            .lineLimit(1)
                                    }
                                    (Text(hit.before).foregroundColor(Palette.textSecondary)
                                        + Text(hit.match).bold().foregroundColor(Palette.accent)
                                        + Text(hit.after).foregroundColor(Palette.textSecondary))
                                        .hubFont(\.footnote)
                                        .lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }
                .frame(maxHeight: 300)
            }
        }
        .onAppear { focused = true }
    }
}
#endif
