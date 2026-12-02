#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import Combine
import HubDesign
import ReadsKit

@MainActor
final class ReaderChromeModel: ObservableObject {
    @Published var visible = false
    @Published private(set) var chapter = ""
    @Published private(set) var progress = 0.0
    @Published var dragging = false
    @Published var sliderValue = 0.0

    let title: String
    var onClose: () -> Void = {}
    var onSettings: () -> Void = {}
    var onSync: () -> Void = {}
    var onBookTap: () -> Void = {}
    @Published var canSync = false
    var onSeek: (Double) -> Void = { _ in }

    init(title: String, progress: Double) {
        self.title = title
        self.progress = progress
        sliderValue = progress
    }

    func update(chapter: String?, progress: Double) {
        self.chapter = chapter ?? ""
        self.progress = progress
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
            if model.canSync {
                button("arrow.triangle.2.circlepath", label: "Sincronizar ahora") { model.onSync() }
            }
            button("textformat.size", label: "Ajustes de lectura") { model.onSettings() }
        }
        .padding(.horizontal, 16)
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
            HStack {
                Text(model.chapter).lineLimit(1)
                Spacer()
                Text(model.percent).monospacedDigit()
            }
            .hubFont(\.caption)
            .foregroundStyle(Palette.textSecondary)
            Slider(value: $model.sliderValue, in: 0...1) { editing in
                model.dragging = editing
                if !editing { model.onSeek(model.sliderValue) }
            }
            .tint(Palette.accent)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassCard(radius: 22)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .foregroundStyle(Palette.textPrimary)
    }
}

@MainActor
final class ReaderContainerController: UIViewController {
    let reader: EPUBReaderController
    private let model: ReaderChromeModel
    private let top: UIHostingController<ReaderTopBar>
    private let bottom: UIHostingController<ReaderBottomBar>
    private var cancellable: AnyCancellable?

    init(reader: EPUBReaderController, model: ReaderChromeModel) {
        self.reader = reader
        self.model = model
        top = UIHostingController(rootView: ReaderTopBar(model: model))
        bottom = UIHostingController(rootView: ReaderBottomBar(model: model))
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
