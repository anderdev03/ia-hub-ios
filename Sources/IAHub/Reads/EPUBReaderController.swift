#if canImport(UIKit)
import Foundation
import UIKit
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
        applied = settings
        view.backgroundColor = Color(rawValue: Int(settings.theme.background)).uiColor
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

    func go(toRemote progress: String, percentage: Double) async -> Bool {
        var target: Locator?
        if let pointer = XPointer(parsing: progress) {
            let order = publication.readingOrder
            let index = pointer.fragment - 1
            if order.indices.contains(index),
               let data = await chapterData(order[index]),
               let chapter = ChapterIndex(xhtml: data),
               let fraction = chapter.fraction(for: pointer),
               let base = await publication.locate(order[index])
            {
                let candidate = base.copy(locations: { $0.progression = fraction })
                let resolved = await publication.locate(candidate) ?? candidate
                if let total = resolved.locations.totalProgression {
                    if SyncDecision.isPlausible(estimated: total, remote: percentage) { target = candidate }
                } else {
                    target = candidate
                }
            }
        }
        if target == nil {
            target = await publication.locate(progression: min(max(percentage, 0), 1))
        }
        guard let target else { return false }
        return await navigator.go(to: target)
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
        case (true, .invert): imageFilter = .invert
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
