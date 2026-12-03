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

struct HighlightRow: Identifiable {
    let id: String
    let text: String
    let note: String
    let color: HighlightColor
}

struct BookmarkRow: Identifiable {
    let id: String
    let title: String
    let detail: String
}

enum ReaderListTab: Hashable {
    case toc
    case bookmarks
    case highlights
}

@MainActor
final class ReaderTocModel: ObservableObject {
    @Published var items: [TocItem] = []
    @Published var loading = true
    @Published var tab: ReaderListTab = .toc
    @Published var bookmarks: [BookmarkRow] = []
    @Published var highlights: [HighlightRow] = []
    var onSelect: (Int) -> Void = { _ in }
    var onSelectBookmark: (String) -> Void = { _ in }
    var onDeleteBookmark: (String) -> Void = { _ in }
    var onSelectHighlight: (String) -> Void = { _ in }
}

@MainActor
final class ReaderHighlightModel: ObservableObject {
    @Published var id = ""
    @Published var text = ""
    @Published var note = ""
    @Published var color: HighlightColor = .yellow
    var onNote: (String) -> Void = { _ in }
    var onColor: (HighlightColor) -> Void = { _ in }
    var onDelete: () -> Void = {}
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
    let theme: ReaderTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SoftSegmented(
                options: [
                    (key: ReaderListTab.toc, label: "Índice"),
                    (key: ReaderListTab.bookmarks, label: "Marcadores"),
                    (key: ReaderListTab.highlights, label: "Subrayados"),
                ],
                selection: $model.tab
            )
            switch model.tab {
            case .toc: tocList
            case .bookmarks: bookmarkList
            case .highlights: highlightList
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

    @ViewBuilder
    private var highlightList: some View {
        if model.highlights.isEmpty {
            note("Aún no hay subrayados. Selecciona texto en el libro y elige Subrayar.")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.highlights) { row in
                        Button {
                            Haptics.selection()
                            model.onSelectHighlight(row.id)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(Color(hex: row.color.hex(for: theme)))
                                    .frame(width: 4)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(row.text)
                                        .hubFont(\.subhead)
                                        .lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                    if !row.note.isEmpty {
                                        Text(row.note)
                                            .hubFont(\.caption)
                                            .foregroundStyle(Palette.textSecondary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                            }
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

struct ReaderHighlightContent: View {
    @ObservedObject var model: ReaderHighlightModel
    let theme: ReaderTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                Text(model.text)
                    .hubFont(\.subhead)
                    .lineLimit(4)
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color(hex: model.color.hex(for: theme)))
                            .frame(width: 4)
                    }
                Spacer(minLength: 0)
                Button {
                    Haptics.tap()
                    model.onDelete()
                } label: {
                    Image(systemName: "trash")
                        .hubFont(\.subhead, weight: .light)
                        .foregroundStyle(Palette.rose)
                        .frame(width: 36, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Borrar subrayado")
            }
            TextField("Añadir una nota", text: $model.note, axis: .vertical)
                .hubFont(\.subhead)
                .lineLimit(1...4)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .softFill(radius: 12)
                .onChange(of: model.note) { value in model.onNote(value) }
            HStack(spacing: 6) {
                ForEach(HighlightColor.tones, id: \.self) { color in swatch(color) }
                Rectangle()
                    .fill(Palette.glassBorder)
                    .frame(width: 1, height: 20)
                    .padding(.horizontal, 3)
                ForEach(HighlightColor.neutrals, id: \.self) { color in swatch(color) }
            }
        }
    }

    private func swatch(_ color: HighlightColor) -> some View {
        Button {
            Haptics.selection()
            model.color = color
            model.onColor(color)
        } label: {
            Circle()
                .fill(Color(hex: color.hex(for: theme)))
                .frame(width: 24, height: 24)
                .overlay(
                    Circle().strokeBorder(Palette.textPrimary.opacity(model.color == color ? 0.9 : 0), lineWidth: 2)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(color.label)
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
