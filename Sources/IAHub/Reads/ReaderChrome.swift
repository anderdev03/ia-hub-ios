#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import Combine
import HubDesign
import ReadsKit

enum ReaderPanel {
    case settings
    case sync
    case toc
    case search
    case note
    case highlight
}

@MainActor
final class ReaderChromeModel: ObservableObject {
    @Published var visible = false
    @Published var panel: ReaderPanel?
    @Published var toast: String?
    @Published var note = ""
    @Published var pageBookmarked = false
    @Published private(set) var chapter = ""
    @Published private(set) var progress = 0.0
    @Published private(set) var position: Int?
    @Published private(set) var totalPositions = 0
    @Published private(set) var chapterLeft = ""
    @Published private(set) var bookLeft = ""
    @Published var dragging = false
    @Published var sliderValue = 0.0

    let title: String
    var onClose: () -> Void = {}
    var onSettings: () -> Void = {}
    var onSync: () -> Void = {}
    var onBookTap: () -> Void = {}
    var onToc: () -> Void = {}
    var onBookmark: () -> Void = {}
    var onHighlightCreated: (HighlightDraft) -> Void = { _ in }
    var onHighlightTapped: (String) -> Void = { _ in }
    var onSearch: () -> Void = {}
    @Published var canSync = false
    var onSeek: (Double) -> Void = { _ in }

    init(title: String, progress: Double) {
        self.title = title
        self.progress = progress
        sliderValue = progress
    }

    func update(chapter: String?, progress: Double, position: Int?, totalPositions: Int, chapterLeft: String, bookLeft: String) {
        self.chapter = chapter ?? ""
        self.progress = progress
        self.position = position
        self.totalPositions = totalPositions
        self.chapterLeft = chapterLeft
        self.bookLeft = bookLeft
        if !dragging { sliderValue = progress }
    }

    var percent: String {
        PercentFormat.text(dragging ? sliderValue : progress)
    }
}

struct ReaderTopBar: View {
    @ObservedObject var model: ReaderChromeModel

    var body: some View {
        HStack(spacing: 12) {
            button("chevron.left", label: "Cerrar libro") { model.onClose() }
            Text(model.title)
                .hubFont(\.subhead, weight: .semibold)
                .lineLimit(1)
                .foregroundStyle(Palette.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassCapsule()
            Spacer(minLength: 0)
            button("magnifyingglass", label: "Buscar en el libro") { model.onSearch() }
            if model.canSync {
                button("arrow.triangle.2.circlepath", label: "Sincronizar ahora") { model.onSync() }
            }
            button("textformat.size", label: "Ajustes de lectura") { model.onSettings() }
        }
        .padding(.horizontal, 16)
        .padding(.leading, ReadsLayout.windowControlsInset)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .foregroundStyle(Palette.textPrimary)
    }

    private func button(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .hubFont(\.body, weight: .light)
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 44, height: 44)
                .glassCapsule(interactive: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct ReaderBottomBar: View {
    @ObservedObject var model: ReaderChromeModel

    var body: some View {
        VStack(spacing: 6) {
            if let toast = model.toast {
                Text(toast)
                    .hubFont(\.caption, weight: .semibold)
                    .foregroundStyle(Palette.sage)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                Button {
                    model.onToc()
                } label: {
                    HStack(spacing: 4) {
                        Text(model.chapter.isEmpty ? "Índice" : model.chapter).lineLimit(1)
                        Image(systemName: "list.bullet").hubFont(\.caption2, weight: .light)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 6)
                Text(pageText).monospacedDigit().lineLimit(1)
                Button {
                    model.onBookmark()
                } label: {
                    Image(systemName: model.pageBookmarked ? "bookmark.fill" : "bookmark")
                        .hubFont(\.subhead, weight: .light)
                        .frame(width: 32, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Marcar esta página")
            }
            .hubFont(\.caption)
            .foregroundStyle(Palette.textSecondary)
            Slider(value: $model.sliderValue, in: 0...1) { editing in
                model.dragging = editing
                if !editing { model.onSeek(model.sliderValue) }
            }
            .tint(Palette.accent)
            if !leftText.isEmpty {
                Text(leftText)
                    .hubFont(\.caption2, digits: true)
                    .foregroundStyle(Palette.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassCard(radius: 22)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .foregroundStyle(Palette.textPrimary)
    }

    private var pageText: String {
        guard let position = model.position, model.totalPositions > 0 else { return model.percent }
        return "Pág. \(position) de \(model.totalPositions) · \(model.percent)"
    }

    private var leftText: String {
        var parts = [String]()
        if !model.chapterLeft.isEmpty { parts.append("\(model.chapterLeft) en el capítulo") }
        if !model.bookLeft.isEmpty { parts.append("\(model.bookLeft) en el libro") }
        return parts.isEmpty ? "" : "Quedan " + parts.joined(separator: " · ")
    }
}

struct ReaderRibbonView: View {
    @ObservedObject var model: ReaderChromeModel

    var body: some View {
        ZStack(alignment: .top) {
            if model.pageBookmarked && !model.visible {
                Button {
                    model.onBookmark()
                } label: {
                    RibbonShape()
                        .fill(Palette.accent.opacity(0.92))
                        .frame(width: 16, height: 30)
                        .shadow(color: Color.black.opacity(0.22), radius: 1.5, x: 0, y: 1)
                        .frame(width: 44, height: 44, alignment: .top)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quitar marcador de esta página")
            }
        }
        .frame(width: 44, height: 44, alignment: .top)
    }
}

struct RibbonShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.width * 0.45))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct ReaderPanelView: View {
    let panel: ReaderPanel
    @ObservedObject var model: ReaderChromeModel
    @ObservedObject var prefs: ReaderPrefs
    @ObservedObject var syncModel: ReaderSyncModel
    @ObservedObject var tocModel: ReaderTocModel
    @ObservedObject var searchModel: ReaderSearchModel
    @ObservedObject var highlightModel: ReaderHighlightModel

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Palette.textTertiary.opacity(0.5))
                .frame(width: 36, height: 4)
                .padding(.top, 8)
                .padding(.bottom, 12)
            content
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
        }
        .glassCard(radius: 24)
        .foregroundStyle(Palette.textPrimary)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { value in
                if value.translation.height > 50 { model.panel = nil }
            }
        )
    }

    @ViewBuilder
    private var content: some View {
        switch panel {
        case .settings:
            ReaderSettingsForm(prefs: prefs)
        case .sync:
            ReaderSyncContent(model: syncModel)
        case .toc:
            ReaderTocContent(model: tocModel, theme: prefs.value.theme)
        case .search:
            ReaderSearchContent(model: searchModel)
        case .note:
            ReaderNoteContent(text: model.note)
        case .highlight:
            ReaderHighlightContent(model: highlightModel, theme: prefs.value.theme)
        }
    }
}

@MainActor
final class ReaderContainerController: UIViewController {
    let reader: EPUBReaderController
    private let model: ReaderChromeModel
    private let top: UIHostingController<ReaderTopBar>
    private let bottom: UIHostingController<ReaderBottomBar>
    private var panelHost: UIHostingController<ReaderPanelView>?
    private let prefs: ReaderPrefs
    private let syncModel: ReaderSyncModel
    private let tocModel: ReaderTocModel
    private let searchModel: ReaderSearchModel
    private let highlightModel: ReaderHighlightModel
    private let fold: UIHostingController<ReaderRibbonView>
    private var cancellable: AnyCancellable?
    private var panelCancellable: AnyCancellable?
    private var ribbonCancellable: AnyCancellable?

    init(
        reader: EPUBReaderController,
        model: ReaderChromeModel,
        prefs: ReaderPrefs,
        syncModel: ReaderSyncModel,
        tocModel: ReaderTocModel,
        searchModel: ReaderSearchModel,
        highlightModel: ReaderHighlightModel
    ) {
        self.reader = reader
        self.model = model
        top = UIHostingController(rootView: ReaderTopBar(model: model))
        bottom = UIHostingController(rootView: ReaderBottomBar(model: model))
        self.prefs = prefs
        self.syncModel = syncModel
        self.tocModel = tocModel
        self.searchModel = searchModel
        self.highlightModel = highlightModel
        fold = UIHostingController(rootView: ReaderRibbonView(model: model))
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        embed(reader)
        reader.view.frame = view.bounds
        reader.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        setup(top)
        setup(bottom)
        fold.view.backgroundColor = .clear
        fold.view.translatesAutoresizingMaskIntoConstraints = false
        embed(fold)
        NSLayoutConstraint.activate([
            fold.view.topAnchor.constraint(equalTo: view.topAnchor),
            fold.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            fold.view.widthAnchor.constraint(equalToConstant: 44),
            fold.view.heightAnchor.constraint(equalToConstant: 44),
        ])
        NSLayoutConstraint.activate([
            top.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            top.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            top.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottom.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            bottom.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottom.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        cancellable = model.$visible.removeDuplicates().sink { [weak self] visible in
            self?.setBars(visible)
        }
        panelCancellable = model.$panel.removeDuplicates().sink { [weak self] kind in
            self?.setPanel(kind)
        }
        ribbonCancellable = model.$pageBookmarked.combineLatest(model.$visible).sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateRibbon() }
        }
        updateRibbon()
    }

    private func setup<Content: View>(_ bar: UIHostingController<Content>) {
        bar.sizingOptions = .intrinsicContentSize
        bar.view.backgroundColor = .clear
        bar.view.translatesAutoresizingMaskIntoConstraints = false
        bar.view.alpha = 0
        bar.view.isHidden = true
        embed(bar)
    }

    private func embed(_ child: UIViewController) {
        addChild(child)
        view.addSubview(child.view)
        child.didMove(toParent: self)
    }

    private func panelView(_ kind: ReaderPanel) -> ReaderPanelView {
        ReaderPanelView(
            panel: kind,
            model: model,
            prefs: prefs,
            syncModel: syncModel,
            tocModel: tocModel,
            searchModel: searchModel,
            highlightModel: highlightModel
        )
    }

    private func setPanel(_ kind: ReaderPanel?) {
        if let kind {
            if let host = panelHost {
                host.rootView = panelView(kind)
                return
            }
            let host = UIHostingController(rootView: panelView(kind))
            host.sizingOptions = .intrinsicContentSize
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            addChild(host)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            let width = host.view.widthAnchor.constraint(equalTo: view.widthAnchor)
            width.priority = .defaultHigh
            NSLayoutConstraint.activate([
                host.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                host.view.widthAnchor.constraint(lessThanOrEqualToConstant: 660),
                width,
                host.view.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            ])
            view.bringSubviewToFront(fold.view)
            host.view.alpha = 0
            host.view.transform = CGAffineTransform(translationX: 0, y: 28)
            view.layoutIfNeeded()
            UIView.animate(withDuration: 0.22) {
                host.view.alpha = 1
                host.view.transform = .identity
            }
            panelHost = host
        } else {
            guard let host = panelHost else { return }
            panelHost = nil
            host.view.isUserInteractionEnabled = false
            UIView.animate(withDuration: 0.18, animations: {
                host.view.alpha = 0
                host.view.transform = CGAffineTransform(translationX: 0, y: 28)
            }, completion: { _ in
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            })
        }
    }

    private func updateRibbon() {
        let show = model.pageBookmarked && !model.visible
        fold.view.isUserInteractionEnabled = show
        fold.view.isHidden = !show
    }

    private func setBars(_ visible: Bool) {
        let bars = [top.view, bottom.view].compactMap { $0 }
        if visible { bars.forEach { $0.isHidden = false } }
        UIView.animate(withDuration: 0.18, animations: {
            bars.forEach { $0.alpha = visible ? 1 : 0 }
        }, completion: { _ in
            if !visible { bars.forEach { $0.isHidden = true } }
        })
    }
}
#endif
