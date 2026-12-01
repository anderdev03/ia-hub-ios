#if canImport(SwiftUI) && canImport(WebKit) && canImport(UIKit)
import SwiftUI
import HubDesign
import WebKit

struct WebScreen: View {
    let title: String
    let url: URL
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.bg.ignoresSafeArea()
            WebView(url: url)
                .ignoresSafeArea(edges: .bottom)
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .hubFont(\.body, weight: .semibold)
                    .foregroundColor(Theme.fg)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .padding(.leading, 12)
            .padding(.top, 8)
            .accessibilityLabel("Volver al hub")
        }
        .preferredColorScheme(.dark)
    }
}

struct WebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsBackForwardNavigationGestures = true
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0x20 / 255, green: 0x20 / 255, blue: 0x21 / 255, alpha: 1)
        view.scrollView.backgroundColor = view.backgroundColor
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}

@MainActor
enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
#else
#if canImport(SwiftUI)
import SwiftUI
enum Haptics {
    static func tap() {}
    static func selection() {}
    static func success() {}
}
struct WebScreen: View {
    let title: String
    let url: URL
    let onClose: () -> Void
    var body: some View { EmptyView() }
}
#endif
#endif
