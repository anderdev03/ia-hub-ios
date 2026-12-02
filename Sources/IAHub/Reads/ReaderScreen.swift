#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReaderControllerView: UIViewControllerRepresentable {
    let opened: OpenedBook
    let initialLocator: String?
    let settings: ReaderSettings
    let model: ReaderChromeModel
    let onPosition: (ReaderPosition) -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        guard let reader = try? EPUBReaderController(book: opened, initialLocator: initialLocator, settings: settings) else {
            return UIViewController()
        }
        reader.onPosition = onPosition
        reader.onTap = { model.visible.toggle() }
        model.onSeek = { [weak reader] value in reader?.seek(toProgression: value) }
        return ReaderContainerController(reader: reader, model: model)
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let container = controller as? ReaderContainerController else { return }
        container.reader.onPosition = onPosition
        container.reader.apply(settings)
    }
}

struct ReaderScreen: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var prefs: ReaderPrefs
    let onClose: () -> Void

    @StateObject private var model: ReaderChromeModel
    @State private var opened: OpenedBook?
    @State private var failed = false
    @State private var showSettings = false

    init(book: Book, library: ReadsLibrary, prefs: ReaderPrefs, onClose: @escaping () -> Void) {
        self.book = book
        self.library = library
        self.prefs = prefs
        self.onClose = onClose
        _model = StateObject(wrappedValue: ReaderChromeModel(title: book.title, progress: book.progress))
    }

    private var theme: ReaderTheme { prefs.value.theme }

    var body: some View {
        ZStack {
            Color(hex: theme.background).ignoresSafeArea()
            if let opened {
                ReaderControllerView(
                    opened: opened,
                    initialLocator: library.state.book(id: book.id)?.locator,
                    settings: prefs.value,
                    model: model,
                    onPosition: handlePosition
                )
                .ignoresSafeArea()
            } else if failed {
                failure
            }
        }
        .statusBarHidden(!model.visible)
        .preferredColorScheme(theme.isDark ? ColorScheme.dark : ColorScheme.light)
        .task {
            model.onClose = onClose
            model.onSettings = { showSettings = true }
            await open()
        }
        .onDisappear { library.flush() }
        .sheet(isPresented: $showSettings) {
            ReaderSettingsSheet(prefs: prefs)
                .presentationDetents([.medium, .large])
        }
    }

    private func open() async {
        guard opened == nil else { return }
        do {
            opened = try await ReadiumEngine.open(library.fileURL(for: book))
            library.markOpened(book.id)
        } catch {
            failed = true
        }
    }

    private func handlePosition(_ value: ReaderPosition) {
        model.update(chapter: value.chapter, progress: value.progress)
        library.recordProgress(id: book.id, progress: value.progress, locator: value.locator)
    }

    private var failure: some View {
        VStack(spacing: 14) {
            Text("No se pudo abrir el libro")
                .hubFont(\.body, design: .serif, italic: true)
                .foregroundStyle(Color(hex: theme.text))
            Button("Volver", action: onClose)
                .tint(Palette.accent)
        }
    }
}
#endif
