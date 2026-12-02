#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsRoot: View {
    let onClose: () -> Void

    @StateObject private var library = ReadsLibrary()
    @StateObject private var prefs = ReaderPrefs()
    @StateObject private var sync = ReadsSync()
    @StateObject private var bookmarks = ReadsBookmarks()
    @StateObject private var highlights = ReadsHighlights()
    @StateObject private var sessions = ReadsSessions()
    @State private var reading: Book?
    @AppStorage(FontSizeSetting.key) private var fontSize = FontSizeSetting.normal
    @AppStorage("finance.appearance") private var appearance = "dark"

    var body: some View {
        ReadsHomeView(library: library, sync: sync, sessions: sessions, onOpen: { reading = $0 }, onClose: onClose)
            .foregroundStyle(Palette.textPrimary)
            .tint(Palette.accent)
            .hubFontScale(fontSize)
            .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
            .fullScreenCover(item: $reading) { book in
                ReaderScreen(book: book, library: library, prefs: prefs, sync: sync, bookmarks: bookmarks, highlights: highlights, sessions: sessions) {
                    library.flush()
                    reading = nil
                }
            }
    }
}
#endif
