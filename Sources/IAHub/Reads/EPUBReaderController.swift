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
    let totalPositions: Int
    let chapterLeft: String
    let bookLeft: String
    let locator: String?
}

@MainActor
final class EPUBReaderController: UIViewController, EPUBNavigatorDelegate {
    var onPosition: ((ReaderPosition) -> Void)?
    var onTap: (() -> Void)?
    var onNote: ((String) -> Void)?
    var onHighlightCreated: ((HighlightDraft) -> Void)?
    var onHighlightTapped: ((String) -> Void)?
    private var highlightLocators = [String: Locator]()
    private var lastHighlights = [HighlightDecoration]()
    private var chapterTitles = [Int: String]()
    private var exactChapterIndices = [String: [Int]]()
    private var resolvedLocators = [String: Locator]()
    private static let highlightGroup = "reads-highlights"
    private(set) var totalPositions = 0
    private var chapterPositions: ChapterPositions?
    private var tocLinks = [Int: Link]()
    private var hitLocators = [Int: Locator]()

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
                preferences: EPUBReaderController.preferences(settings),
                editingActions: EditingAction.defaultActions + [
                    EditingAction(title: "Subrayar", action: #selector(EPUBReaderController.highlightSelection)),
                ],
                decorationTemplates: HTMLDecorationTemplate.defaultTemplates(alpha: 0.45)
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

        navigator.observeDecorationInteractions(inGroup: EPUBReaderController.highlightGroup) { [weak self] event in
            self?.onHighlightTapped?(event.decoration.id)
        }

        let publication = publication
        Task { [weak self] in
            if case .success(let groups) = await publication.positionsByReadingOrder() {
                self?.chapterPositions = ChapterPositions(counts: groups.map { $0.count })
                self?.totalPositions = groups.reduce(0) { $0 + $1.count }
            }
            await self?.loadChapterTitles()
        }
    }

    func apply(_ settings: ReaderSettings) {
        guard settings != applied else { return }
        let styleChanged = applied.highlightLine != settings.highlightLine || applied.theme != settings.theme
        applied = settings
        view.backgroundColor = Color(rawValue: Int(settings.theme.background)).uiColor
        if styleChanged { applyHighlights(lastHighlights) }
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

    var currentProgress: Double? { navigator.currentLocation?.locations.totalProgression }

    struct PushPayload {
        let progress: String
        let percentage: Double
        let summary: String
    }

    private var cachedChapter: (index: Int, chapter: ChapterIndex)?

    private func chapterIndex(at index: Int) async -> ChapterIndex? {
        if let cachedChapter, cachedChapter.index == index { return cachedChapter.chapter }
        let order = publication.readingOrder
        guard order.indices.contains(index),
              let data = await chapterData(order[index]),
              let chapter = ChapterIndex(xhtml: data)
        else { return nil }
        cachedChapter = (index, chapter)
        return chapter
    }

    func currentPushPayload() async -> PushPayload? {
        guard let current = navigator.currentLocation,
              let index = publication.readingOrder.firstIndexWithHREF(current.href),
              let chapter = await chapterIndex(at: index)
        else { return nil }
        let fraction = current.locations.progression ?? 0
        var pointer: XPointer?
        var summary = ""
        if let first = await navigator.firstVisibleElementLocator(), let highlight = first.text.highlight {
            pointer = chapter.pointer(forSnippet: highlight, near: fraction, fragment: index + 1)
            summary = String(highlight.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(90))
        }
        if pointer == nil {
            pointer = chapter.pointer(forFraction: fraction, fragment: index + 1)
        }
        guard let pointer else { return nil }
        let percentage = current.locations.totalProgression ?? fraction
        return PushPayload(progress: pointer.description, percentage: percentage, summary: summary)
    }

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
        let position = locator.locations.position
        var chapterLeft = ""
        var bookLeft = ""
        if let position {
            if let chapterPositions, let index = publication.readingOrder.firstIndexWithHREF(locator.href),
               let left = chapterPositions.positionsLeft(inChapter: index, at: position) {
                chapterLeft = ReadingTime.leftText(positionsLeft: left)
            }
            if totalPositions > 0 {
                bookLeft = ReadingTime.leftText(positionsLeft: max(totalPositions - position, 0))
            }
        }
        onPosition?(
            ReaderPosition(
                progress: locator.locations.totalProgression ?? 0,
                chapterProgress: locator.locations.progression ?? 0,
                chapter: locator.title,
                position: position,
                totalPositions: totalPositions,
                chapterLeft: chapterLeft,
                bookLeft: bookLeft,
                locator: json
            )
        )
    }

    @objc func highlightSelection() {
        guard let selection = navigator.currentSelection else { return }
        let locator = selection.locator
        let text = locator.text.highlight ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let spine = publication.readingOrder.firstIndexWithHREF(locator.href) ?? 0
        let json = (try? locator.jsonString()) ?? ""
        navigator.clearSelection()
        onHighlightCreated?(HighlightDraft(locator: json, spine: spine, chapter: locator.title ?? "", text: text))
    }

    func applyHighlights(_ list: [HighlightDecoration]) {
        lastHighlights = list
        highlightLocators = [:]
        var decorations = [Decoration]()
        for item in list {
            guard let locator = highlightLocator(for: item) else { continue }
            highlightLocators[item.id] = locator
            decorations.append(
                Decoration(
                    id: item.id,
                    locator: locator,
                    style: applied.highlightLine
                        ? .underline(tint: UIColor(rgb: item.color.hex(for: applied.theme)), isActive: false)
                        : .highlight(tint: UIColor(rgb: item.color.hex(for: applied.theme)), isActive: false)
                )
            )
        }
        navigator.apply(decorations: decorations, in: EPUBReaderController.highlightGroup)
    }

    func goToHighlight(_ id: String) async -> Bool {
        guard let locator = highlightLocators[id] else { return false }
        return await navigator.go(to: locator)
    }

    func applyHighlightsResolving(_ list: [HighlightDecoration]) async -> [HighlightResolution] {
        let resolutions = await resolveHighlights(list)
        applyHighlights(list)
        return resolutions
    }

    private func resolveHighlights(_ list: [HighlightDecoration]) async -> [HighlightResolution] {
        if exactChapterIndices.isEmpty { await loadChapterTitles() }
        let order = publication.readingOrder
        var resolutions = [HighlightResolution]()
        for item in list where (item.locator ?? "").isEmpty && resolvedLocators[item.id] == nil {
            var index: Int?
            if item.spine > 0, order.indices.contains(item.spine) {
                index = item.spine
            } else if let matches = exactChapterIndices[item.chapter.trimmingCharacters(in: .whitespacesAndNewlines)], matches.count == 1 {
                index = matches.first
            }
            var locator: Locator?
            if let index, order.indices.contains(index) {
                let link = order[index]
                locator = Locator(href: link.url(), mediaType: link.mediaType ?? .xhtml, text: Locator.Text(highlight: item.text))
            } else {
                locator = await locatorBySearch(item.text)
            }
            guard let locator, let json = try? locator.jsonString() else { continue }
            resolvedLocators[item.id] = locator
            resolutions.append(
                HighlightResolution(id: item.id, locator: json, spine: order.firstIndexWithHREF(locator.href) ?? 0)
            )
        }
        return resolutions
    }

    private func locatorBySearch(_ text: String) async -> Locator? {
        let snippet = String(text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(60))
        guard snippet.count >= 6, case .success(let iterator) = await publication.search(query: snippet) else { return nil }
        defer { iterator.close() }
        guard case .success(let collection?) = await iterator.next(), let first = collection.locators.first else { return nil }
        return first.copy(text: { $0.highlight = text })
    }

    private func highlightLocator(for item: HighlightDecoration) -> Locator? {
        if let cached = resolvedLocators[item.id] { return cached }
        if let json = item.locator, !json.isEmpty, let locator = try? Locator(jsonString: json) { return locator }
        let order = publication.readingOrder
        guard order.indices.contains(item.spine) else { return nil }
        let link = order[item.spine]
        return Locator(href: link.url(), mediaType: link.mediaType ?? .xhtml, text: Locator.Text(highlight: item.text))
    }

    private func loadChapterTitles() async {
        guard case .success(let links) = await publication.tableOfContents() else { return }
        let order = publication.readingOrder
        var byIndex = [Int: String]()
        func walk(_ links: [Link]) {
            for link in links {
                if let index = order.firstIndexWithHREF(link.url()), byIndex[index] == nil {
                    let title = (link.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !title.isEmpty { byIndex[index] = title }
                }
                walk(link.children)
            }
        }
        walk(links)
        var byTitle = [String: [Int]]()
        for (index, title) in byIndex { byTitle[title, default: []].append(index) }
        exactChapterIndices = byTitle
        var filled = [Int: String]()
        var last: String?
        for index in order.indices {
            if let title = byIndex[index] { last = title }
            if let last { filled[index] = last }
        }
        chapterTitles = filled
    }

    func bookmarkLabel(xpath: String, percentage: Double) -> String {
        var title = "Capítulo"
        if let pointer = XPointer(parsing: xpath) {
            title = chapterTitles[pointer.fragment - 1] ?? "Capítulo \(pointer.fragment)"
        }
        guard totalPositions > 0 else { return title }
        let page = min(max(Int((percentage * Double(totalPositions)).rounded()), 1), totalPositions)
        return "\(title) · pág. \(page)"
    }

    func isBookmarkVisible(xpaths: [String]) async -> Bool {
        guard let current = navigator.currentLocation,
              let index = publication.readingOrder.firstIndexWithHREF(current.href),
              let chapter = await chapterIndex(at: index)
        else { return false }
        var selectors = [String]()
        for xpath in xpaths {
            guard let pointer = XPointer(parsing: xpath), pointer.fragment == index + 1,
                  let anchor = chapter.anchor(for: pointer) else { continue }
            selectors.append(anchor.cssSelector)
        }
        guard !selectors.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: selectors),
              let json = String(data: data, encoding: .utf8)
        else { return false }
        let script = """
        (function (selectors) {
          for (var i = 0; i < selectors.length; i++) {
            var element = null;
            try { element = document.querySelector(selectors[i]); } catch (e) { element = null; }
            if (!element) { continue; }
            var rect = element.getBoundingClientRect();
            if (rect.right > 0 && rect.left < window.innerWidth && rect.bottom > 0 && rect.top < window.innerHeight) { return true; }
          }
          return false;
        })(\(json));
        """
        if case .success(let value) = await navigator.evaluateJavaScript(script) {
            return (value as? Bool) ?? ((value as? NSNumber)?.boolValue ?? false)
        }
        return false
    }

    func tableOfContents() async -> [TocItem] {
        guard case .success(let links) = await publication.tableOfContents() else { return [] }
        tocLinks = [:]
        var items = [TocItem]()
        func walk(_ links: [Link], level: Int) {
            for link in links {
                let id = items.count
                tocLinks[id] = link
                let title = (link.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                items.append(TocItem(id: id, title: title.isEmpty ? "Sin título" : title, level: level))
                walk(link.children, level: level + 1)
            }
        }
        walk(links, level: 0)
        return items
    }

    func goToToc(_ id: Int) async -> Bool {
        guard let link = tocLinks[id] else { return false }
        return await navigator.go(to: link)
    }

    func search(_ query: String) async -> [SearchHit] {
        hitLocators = [:]
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, case .success(let iterator) = await publication.search(query: text) else { return [] }
        var hits = [SearchHit]()
        while hits.count < 60, case .success(let collection?) = await iterator.next() {
            for locator in collection.locators where hits.count < 60 {
                let id = hits.count
                hitLocators[id] = locator
                hits.append(
                    SearchHit(
                        id: id,
                        chapter: locator.title ?? "",
                        before: String((locator.text.before ?? "").suffix(40)),
                        match: locator.text.highlight ?? "",
                        after: String((locator.text.after ?? "").prefix(70))
                    )
                )
            }
        }
        iterator.close()
        return hits
    }

    func goToHit(_ id: Int) async -> Bool {
        guard let locator = hitLocators[id] else { return false }
        return await navigator.go(to: locator)
    }

    func navigator(_ navigator: Navigator, shouldNavigateToNoteAt link: Link, content: String, referrer: String?) -> Bool {
        let text = EPUBReaderController.plainText(fromHTML: content)
        guard !text.isEmpty, onNote != nil else { return true }
        onNote?(text)
        return false
    }

    private static func plainText(fromHTML html: String) -> String {
        if let data = html.data(using: .utf8),
           let attributed = try? NSAttributedString(
               data: data,
               options: [
                   .documentType: NSAttributedString.DocumentType.html,
                   .characterEncoding: String.Encoding.utf8.rawValue,
               ],
               documentAttributes: nil
           ) {
            return attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func navigator(_ navigator: Navigator, presentError error: NavigatorError) {}

    func navigator(_ navigator: EPUBNavigatorViewController, setupUserScripts userContentController: WKUserContentController) {
        userContentController.addUserScript(
            WKUserScript(source: EPUBReaderController.imageScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        )
    }

    private static let imageScript = """
    (function () {
      if (window.__readsImages) { return; }
      window.__readsImages = true;
      var root = document.documentElement;
      var holderId = 'reads-img-holder';
      var styleId = 'reads-img-style';
      var filterId = 'reads-img-filter';
      function parse(value) {
        var match = /^#([0-9a-f]{6})$/i.exec((value || '').trim());
        if (!match) { return null; }
        var n = parseInt(match[1], 16);
        return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
      }
      function clear() {
        var holder = document.getElementById(holderId);
        var style = document.getElementById(styleId);
        if (holder) { holder.remove(); }
        if (style) { style.remove(); }
      }
      function sync() {
        var computed = getComputedStyle(root);
        var on = (computed.getPropertyValue('--USER__invertImages') || '').indexOf('readium-invert-on') >= 0;
        var background = parse(computed.getPropertyValue('--USER__backgroundColor'));
        var text = parse(computed.getPropertyValue('--USER__textColor'));
        if (!on || !background || !text) { clear(); return; }
        var rows = [];
        for (var i = 0; i < 3; i++) {
          var low = background[i] / 255;
          var high = text[i] / 255;
          var row = [0, 0, 0, 0, high];
          row[i] = -(high - low);
          rows.push(row.join(' '));
        }
        rows.push('0 0 0 1 0');
        var markup = '<svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" aria-hidden="true">'
          + '<filter id="' + filterId + '" color-interpolation-filters="sRGB">'
          + '<feColorMatrix type="matrix" values="' + rows.join(' ') + '"/></filter></svg>';
        var holder = document.getElementById(holderId);
        if (!holder) {
          holder = document.createElement('div');
          holder.id = holderId;
          holder.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden;';
          (document.body || root).appendChild(holder);
        }
        if (holder.getAttribute('data-values') !== rows.join(' ')) {
          holder.setAttribute('data-values', rows.join(' '));
          holder.innerHTML = markup;
        }
        if (!document.getElementById(styleId)) {
          var style = document.createElement('style');
          style.id = styleId;
          style.textContent = 'img, svg image { filter: url(#' + filterId + ') !important; -webkit-filter: url(#' + filterId + ') !important; }';
          (document.head || root).appendChild(style);
        }
      }
      var lineStyleId = 'reads-line-style';
      function syncLineHeight() {
        var value = (getComputedStyle(root).getPropertyValue('--USER__lineHeight') || '').trim();
        var style = document.getElementById(lineStyleId);
        if (!value) { if (style) { style.remove(); } return; }
        if (!style) {
          style = document.createElement('style');
          style.id = lineStyleId;
          (document.head || root).appendChild(style);
        }
        var css = 'body, body p, body li, body div, body blockquote, body dd, body dt, body td { line-height: ' + value + ' !important; }';
        if (style.textContent !== css) { style.textContent = css; }
      }
      function syncAll() { sync(); syncLineHeight(); }
      new MutationObserver(syncAll).observe(root, { attributes: true, attributeFilter: ['style'] });
      syncAll();
    })();
    """

    private static func preferences(_ settings: ReaderSettings) -> EPUBPreferences {
        let family: FontFamily?
        switch settings.font {
        case .book: family = nil
        case .serif: family = .serif
        case .sans: family = .sansSerif
        case .dyslexic: family = .accessibleDfA
        default: family = settings.font.systemName.map { FontFamily(rawValue: $0) }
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
            columnCount: settings.twoColumns ? .auto : .one,
            fontFamily: family,
            fontSize: settings.fontScale,
            fontWeight: abs(settings.fontWeight - 1.0) < 0.001 ? nil : settings.fontWeight,
            imageFilter: imageFilter,
            lineHeight: settings.lineHeight,
            pageMargins: settings.margins,
            publisherStyles: false,
            scroll: settings.scroll,
            textColor: Color(rawValue: Int(settings.theme.text)),
            theme: theme
        )
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
#endif
