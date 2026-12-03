#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

enum ReadsRoute: Identifiable, Equatable {
    case detail(String)
    case reader(Book)

    var id: String {
        switch self {
        case .detail(let id): return "d-\(id)"
        case .reader(let book): return "r-\(book.id)"
        }
    }
}

struct ReadsRoot: View {
    let onClose: () -> Void

    @StateObject private var library = ReadsLibrary()
    @StateObject private var prefs = ReaderPrefs()
    @StateObject private var sync = ReadsSync()
    @StateObject private var bookmarks = ReadsBookmarks()
    @StateObject private var highlights = ReadsHighlights()
    @StateObject private var sessions = ReadsSessions()
    @State private var route: ReadsRoute?
    @AppStorage(FontSizeSetting.key) private var fontSize = FontSizeSetting.normal
    @AppStorage("finance.appearance") private var appearance = "dark"

    var body: some View {
        ReadsHomeView(library: library, sync: sync, sessions: sessions, onOpen: { route = .detail($0.id) }, onClose: onClose)
            .foregroundStyle(Palette.textPrimary)
            .tint(Palette.accent)
            .hubFontScale(fontSize)
            .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
            .fullScreenCover(item: $route) { current in
                switch current {
                case .detail(let id):
                    ReadsBookDetailView(
                        bookID: id,
                        library: library,
                        sessions: sessions,
                        highlights: highlights,
                        bookmarks: bookmarks,
                        onRead: {
                            if let book = library.state.books.first(where: { $0.id == id }) { route = .reader(book) }
                        },
                        onClose: { route = nil }
                    )
                    .foregroundStyle(Palette.textPrimary)
                    .tint(Palette.accent)
                    .hubFontScale(fontSize)
                    .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
                case .reader(let book):
                    ReaderScreen(book: book, library: library, prefs: prefs, sync: sync, bookmarks: bookmarks, highlights: highlights, sessions: sessions) {
                        library.flush()
                        route = .detail(book.id)
                    }
                }
            }
    }
}
#endif
