#if canImport(UIKit)
import Foundation
import UIKit
import WebKit
import ReadiumShared
import ReadiumNavigator
import ReadsKit

struct ReaderPosition {
    let progress: Double
    let chapterProgress: Double
    let chapter: String?
    let position: Int?
    let locator: String?
}

@MainActor
final class EPUBReaderController: UIViewController, EPUBNavigatorDelegate {
    var onPosition: ((ReaderPosition) -> Void)?
    var onTap: (() -> Void)?
    private(set) var totalPositions = 0

    private let publication: Publication
    private let navigator: EPUBNavigatorViewController
    private var applied: ReaderSettings
    private var adapter: DirectionalNavigationAdapter?

    init(book: OpenedBook, initialLocator: String?, settings: ReaderSettings) throws {
        publication = book.publication
        applied = settings
        let initial = initialLocator.flatMap { try? Locator(jsonString: $0) }
        navigator = try EPUBNavigatorViewController(
            publication: book.publication,
            initialLocation: initial,
            config: EPUBNavigatorViewController.Configuration(
                preferences: EPUBReaderController.preferences(settings)
            )
        )
        super.init(nibName: nil, bundle: nil)
        navigator.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Color(rawValue: Int(applied.theme.background)).uiColor
        addChild(navigator)
        navigator.view.frame = view.bounds
        navigator.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(navigator.view)
        navigator.didMove(toParent: self)

        adapter = DirectionalNavigationAdapter(
            pointerPolicy: .init(types: [.mouse, .touch]),
            animatedTransition: false
        )
        adapter?.bind(to: navigator)
        navigator.addObserver(.activate { [weak self] _ in
            self?.onTap?()
            return true
        })

        let publication = publication
        Task { [weak self] in
            if case .success(let list) = await publication.positions() {
                self?.totalPositions = list.count
            }
        }
    }

    func apply(_ settings: ReaderSettings) {
        guard settings != applied else { return }
        let invertChanged = applied.invertImages != settings.invertImages
            || (settings.invertImages && applied.theme != settings.theme)
        applied = settings
        view.backgroundColor = Color(rawValue: Int(settings.theme.background)).uiColor
        if invertChanged {
            let script = EPUBReaderController.imageScript(settings)
            let navigator = navigator
            Task { _ = await navigator.evaluateJavaScript(script) }
        }
        navigator.submitPreferences(EPUBReaderController.preferences(settings))
    }

    func seek(toProgression value: Double) {
        let publication = publication
        let navigator = navigator
        Task {
            if let locator = await publication.locate(progression: min(max(value, 0), 1)) {
                _ = await navigator.go(to: locator)
            }
        }
    }

    enum RemotePlacement {
        case ahead
        case same
        case behind
    }

    var hasLocation: Bool { navigator.currentLocation != nil }

    func resolve(progress: String, percentage: Double) async -> Locator? {
        if let pointer = XPointer(parsing: progress) {
            let order = publication.readingOrder
            let index = pointer.fragment - 1
            if order.indices.contains(index),
               let data = await chapterData(order[index]),
               let chapter = ChapterIndex(xhtml: data),
               let anchor = chapter.anchor(for: pointer),
               let base = await publication.locate(order[index])
            {
                let candidate = base.copy(locations: { $0.progression = anchor.fraction })
                let resolved = await publication.locate(candidate) ?? candidate
                let plausible: Bool
                if let total = resolved.locations.totalProgression {
                    plausible = SyncDecision.isPlausible(estimated: total, remote: percentage)
                } else {
                    plausible = true
                }
                if plausible {
                    return candidate.copy(
                        locations: { $0.otherLocations["cssSelector"] = .string(anchor.cssSelector) },
                        text: {
                            $0.highlight = anchor.highlight
                            $0.before = anchor.before
                        }
                    )
                }
            }
        }
        return await publication.locate(progression: min(max(percentage, 0), 1))
    }

    func placement(of target: Locator) -> RemotePlacement? {
        guard let current = navigator.currentLocation else { return nil }
        let order = publication.readingOrder
        guard let targetIndex = order.firstIndexWithHREF(target.href),
              let currentIndex = order.firstIndexWithHREF(current.href)
        else { return nil }
        if targetIndex != currentIndex { return targetIndex > currentIndex ? .ahead : .behind }
        let delta = (target.locations.progression ?? 0) - (current.locations.progression ?? 0)
        if delta > 0.03 { return .ahead }
        if delta < -0.03 { return .behind }
        return .same
    }

    func go(toRemote progress: String, percentage: Double) async -> Bool {
        guard let target = await resolve(progress: progress, percentage: percentage) else { return false }
        if await navigator.go(to: target) { return true }
        let plain = target.copy(
            locations: { $0.otherLocations["cssSelector"] = nil },
            text: { $0 = Locator.Text() }
        )
        return await navigator.go(to: plain)
    }

    func remotePlacement(progress: String, percentage: Double) async -> RemotePlacement? {
        guard let target = await resolve(progress: progress, percentage: percentage) else { return nil }
        return placement(of: target)
    }

    private func chapterData(_ link: Link) async -> Data? {
        guard let resource = publication.get(link) else { return nil }
        if case .success(let data) = await resource.read(range: nil) { return data }
        return nil
    }

    func navigator(_ navigator: Navigator, locationDidChange locator: Locator) {
        let json = try? locator.jsonString()
        onPosition?(
            ReaderPosition(
                progress: locator.locations.totalProgression ?? 0,
                chapterProgress: locator.locations.progression ?? 0,
                chapter: locator.title,
                position: locator.locations.position,
                locator: json
            )
        )
    }

    func navigator(_ navigator: Navigator, presentError error: NavigatorError) {}

    func navigator(_ navigator: EPUBNavigatorViewController, setupUserScripts userContentController: WKUserContentController) {
        let source = EPUBReaderController.imageScript(applied)
        userContentController.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
    }

    private static func imageScript(_ settings: ReaderSettings) -> String {
        let enabled = settings.invertImages
        let values = settings.invertMatrix.map { String(format: "%.4f", $0) }.joined(separator: " ")
        return """
        (function () {
          var styleId = 'reads-img-style';
          var filterId = 'reads-img-filter';
          var style = document.getElementById(styleId);
          var holder = document.getElementById(filterId + '-svg');
          if (!\(enabled)) {
            if (style) { style.remove(); }
            if (holder) { holder.remove(); }
            return;
          }
          var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" style="position:absolute" aria-hidden="true">'
            + '<filter id="' + filterId + '" color-interpolation-filters="sRGB">'
            + '<feColorMatrix type="matrix" values="\(values)"/></filter></svg>';
          if (!holder) {
            holder = document.createElement('div');
            holder.id = filterId + '-svg';
            holder.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden;';
            (document.body || document.documentElement).appendChild(holder);
          }
          holder.innerHTML = svg;
          if (!style) {
            style = document.createElement('style');
            style.id = styleId;
            (document.head || document.documentElement).appendChild(style);
          }
          style.textContent = 'img, svg image { filter: url(#' + filterId + ') !important; }';
        })();
        """
    }

    private static func preferences(_ settings: ReaderSettings) -> EPUBPreferences {
        let family: FontFamily?
        switch settings.font {
        case .book: family = nil
        case .serif: family = .serif
        case .sans: family = .sansSerif
        case .dyslexic: family = .accessibleDfA
        }
        let theme: ReadiumNavigator.Theme
        switch settings.theme {
        case .sepia: theme = .sepia
        case .dark, .black: theme = .dark
        }
        let imageFilter: ImageFilter?
        switch (settings.theme.isDark, settings.imageMode) {
        case (true, .darken): imageFilter = .darken
        default: imageFilter = nil
        }
        return EPUBPreferences(
            backgroundColor: Color(rawValue: Int(settings.theme.background)),
            columnCount: .one,
            fontFamily: family,
            fontSize: settings.fontScale,
            hyphens: settings.hyphens,
            imageFilter: imageFilter,
            lineHeight: settings.lineHeight,
            pageMargins: settings.margins,
            publisherStyles: settings.publisherStyles,
            scroll: settings.scroll,
            textAlign: settings.justify ? .justify : .start,
            textColor: Color(rawValue: Int(settings.theme.text)),
            theme: theme
        )
    }
}
#endif
