#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

final class ReaderHandle {
    weak var controller: EPUBReaderController?
}

struct ReaderControllerView: UIViewControllerRepresentable {
    let opened: OpenedBook
    let initialLocator: String?
    let settings: ReaderSettings
    let handle: ReaderHandle
    let onPosition: (ReaderPosition) -> Void
    let onTap: () -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        guard let controller = try? EPUBReaderController(book: opened, initialLocator: initialLocator, settings: settings) else {
            return UIViewController()
        }
        controller.onPosition = onPosition
        controller.onTap = onTap
        handle.controller = controller
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let reader = controller as? EPUBReaderController else { return }
        reader.onPosition = onPosition
        reader.onTap = onTap
        reader.apply(settings)
    }
}

struct ReaderScreen: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var prefs: ReaderPrefs
    let onClose: () -> Void

    @State private var opened: OpenedBook?
    @State private var failed = false
    @State private var chrome = false
    @State private var showSettings = false
    @State private var position: ReaderPosition?
    @State private var dragging = false
    @State private var sliderValue = 0.0
    @State private var handle = ReaderHandle()

    private var theme: ReaderTheme { prefs.value.theme }
    private var background: Color { Color(hex: theme.background) }
    private var foreground: Color { Color(hex: theme.text) }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            if let opened {
                ReaderControllerView(
                    opened: opened,
                    initialLocator: library.state.book(id: book.id)?.locator,
                    settings: prefs.value,
                    handle: handle,
                    onPosition: handlePosition,
                    onTap: toggleChrome
                )
                .ignoresSafeArea()
                .allowsHitTesting(!chrome)
            } else if failed {
                failure
            }
            if chrome, opened != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { toggleChrome() }
                VStack {
                    topBar
                    Spacer()
                    bottomBar
                }
                .transition(.opacity)
            }
        }
        .statusBarHidden(!chrome)
        .preferredColorScheme(theme.isDark ? ColorScheme.dark : ColorScheme.light)
        .task { await open() }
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
        position = value
        if !dragging { sliderValue = value.progress }
        library.recordProgress(id: book.id, progress: value.progress, locator: value.locator)
    }

    private func toggleChrome() {
        withAnimation(.easeOut(duration: 0.18)) { chrome.toggle() }
    }

    private var failure: some View {
        VStack(spacing: 14) {
            Text("No se pudo abrir el libro")
                .hubFont(\.body, design: .serif, italic: true)
                .foregroundStyle(foreground)
            Button("Volver", action: onClose)
                .tint(Palette.accent)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            circleButton("chevron.left", label: "Cerrar libro", action: onClose)
            Text(book.title)
                .hubFont(\.subhead, weight: .semibold)
                .lineLimit(1)
                .foregroundStyle(Palette.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassCapsule()
            Spacer(minLength: 0)
            circleButton("textformat.size", label: "Ajustes de lectura") { showSettings = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func circleButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .hubFont(\.body, weight: .light)
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 40, height: 40)
                .glassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            HStack {
                Text(position?.chapter ?? "")
                    .lineLimit(1)
                Spacer()
                Text(percent)
                    .monospacedDigit()
            }
            .hubFont(\.caption)
            .foregroundStyle(Palette.textSecondary)
            Slider(value: $sliderValue, in: 0...1) { editing in
                dragging = editing
                if !editing { handle.controller?.seek(toProgression: sliderValue) }
            }
            .tint(Palette.accent)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassCard(radius: 22)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var percent: String {
        let value = dragging ? sliderValue : (position?.progress ?? book.progress)
        return "\(Int((value * 100).rounded(.down))) %"
    }
}
#endif
