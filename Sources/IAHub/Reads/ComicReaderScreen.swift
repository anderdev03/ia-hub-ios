#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import HubDesign
import ReadiumShared
import ReadsKit

@MainActor
final class ComicPages: ObservableObject {
    private let publication: Publication
    private let links: [ReadiumShared.Link]
    private let cache = NSCache<NSNumber, UIImage>()

    init(publication: Publication) {
        self.publication = publication
        self.links = publication.readingOrder
    }

    var count: Int { links.count }

    func image(_ page: Int) async -> UIImage? {
        guard links.indices.contains(page) else { return nil }
        let key = NSNumber(value: page)
        if let cached = cache.object(forKey: key) { return cached }
        guard let resource = publication.get(links[page]) else { return nil }
        guard case .success(let data) = await resource.read(range: nil) else { return nil }
        let decoded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let image = UIImage(data: data) else { return nil }
            return image.preparingForDisplay() ?? image
        }.value
        if let decoded { cache.setObject(decoded, forKey: key) }
        return decoded
    }

    func spreadImage(_ pages: [Int], rtl: Bool) async -> UIImage? {
        var images = [UIImage]()
        for page in pages {
            if let image = await image(page) { images.append(image) }
        }
        guard !images.isEmpty else { return nil }
        guard images.count > 1 else { return images[0] }
        let ordered = rtl ? Array(images.reversed()) : images
        return await Task.detached(priority: .userInitiated) {
            let height = ordered.map { $0.size.height }.max() ?? 1
            let widths = ordered.map { $0.size.width * height / max($0.size.height, 1) }
            let size = CGSize(width: widths.reduce(0, +), height: height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                var x: CGFloat = 0
                for (image, width) in zip(ordered, widths) {
                    image.draw(in: CGRect(x: x, y: 0, width: width, height: height))
                    x += width
                }
            }
        }.value
    }

    func prefetch(_ pages: [Int]) {
        for page in pages where links.indices.contains(page) {
            Task { _ = await image(page) }
        }
    }
}

final class ZoomScrollView: UIScrollView {
    let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale == 1 { imageView.frame = bounds }
    }
}

struct ComicZoomView: UIViewRepresentable {
    let image: UIImage
    let onTap: (Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onTap: onTap) }

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = ZoomScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 4
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.backgroundColor = .clear
        scroll.imageView.image = image
        context.coordinator.scroll = scroll
        let double = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.singleTap(_:)))
        single.require(toFail: double)
        scroll.addGestureRecognizer(double)
        scroll.addGestureRecognizer(single)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        context.coordinator.onTap = onTap
        guard let zoom = scroll as? ZoomScrollView, zoom.imageView.image !== image else { return }
        zoom.setZoomScale(1, animated: false)
        zoom.imageView.image = image
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var onTap: (Double) -> Void
        weak var scroll: ZoomScrollView?

        init(onTap: @escaping (Double) -> Void) {
            self.onTap = onTap
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? ZoomScrollView)?.imageView
        }

        @objc func singleTap(_ gesture: UITapGestureRecognizer) {
            guard let scroll, scroll.bounds.width > 0 else { return }
            let fraction = gesture.location(in: scroll).x / scroll.bounds.width
            onTap(Double(fraction))
        }

        @objc func doubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scroll else { return }
            if scroll.zoomScale > 1.01 {
                scroll.setZoomScale(1, animated: true)
                return
            }
            let point = gesture.location(in: scroll.imageView)
            let scale: CGFloat = 2.5
            let size = CGSize(width: scroll.bounds.width / scale, height: scroll.bounds.height / scale)
            scroll.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}

private struct ComicSpreadView: View {
    let pages: ComicPages
    let spread: ComicSpread
    let rtl: Bool
    let onTap: (Double) -> Void
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black
            if let image {
                ComicZoomView(image: image, onTap: onTap)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: "\(spread.pages)-\(rtl)") {
            image = await pages.spreadImage(spread.pages, rtl: rtl)
        }
    }
}

struct ComicReaderScreen: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sync: ReadsSync
    @ObservedObject var sessions: ReadsSessions
    let finish: FinishHandlers
    let onClose: () -> Void

    @State private var pages: ComicPages?
    @State private var failed = false
    @State private var current = 0
    @State private var chrome = true
    @State private var rtl: Bool
    @State private var double: Bool
    @State private var sessionOpen = false
    @State private var showFinish = false
    @State private var finishShown = false
    @State private var notice: String?
    @Environment(\.scenePhase) private var scenePhase

    init(book: Book, library: ReadsLibrary, sync: ReadsSync, sessions: ReadsSessions, finish: FinishHandlers, onClose: @escaping () -> Void) {
        self.book = book
        self.library = library
        self.sync = sync
        self.sessions = sessions
        self.finish = finish
        self.onClose = onClose
        _rtl = State(initialValue: book.comicRTL ?? false)
        _double = State(initialValue: book.comicDouble ?? false)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let pages {
                GeometryReader { proxy in
                    reader(pages, landscape: proxy.size.width > proxy.size.height)
                }
                .ignoresSafeArea()
                if chrome { chromeOverlay(pages) }
                if let notice {
                    VStack {
                        Text(notice)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(.black.opacity(0.78)))
                            .padding(.top, 60)
                        Spacer()
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            } else if failed {
                VStack(spacing: 14) {
                    Text("No se pudo abrir este cómic.")
                        .foregroundStyle(.white)
                    Button("Cerrar", action: onClose).foregroundStyle(.white)
                }
            } else {
                ProgressView().tint(.white)
            }
        }
        .statusBarHidden(!chrome)
        .preferredColorScheme(.dark)
        .task { await open() }
        .onDisappear { finishSession() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { startSession() } else { finishSession() }
        }
        .onChange(of: current) { _ in saveProgress() }
        .onChange(of: rtl) { value in library.setComicOptions(book.id, rtl: value) }
        .onChange(of: double) { value in library.setComicOptions(book.id, double: value) }
        .sheet(isPresented: $showFinish) {
            ReadsFinishSheet(bookID: book.id, library: library, sessions: sessions, sync: sync, handlers: finish) { showFinish = false }
        }
    }

    private func spreads(_ pages: ComicPages, landscape: Bool) -> [ComicSpread] {
        ComicLayout.spreads(pageCount: pages.count, double: double && landscape)
    }

    private func reader(_ pages: ComicPages, landscape: Bool) -> some View {
        let list = spreads(pages, landscape: landscape)
        let display = rtl ? Array(list.reversed()) : list
        let selected = list.isEmpty ? 0 : list[ComicLayout.spreadIndex(containing: current, in: list)].first
        return TabView(selection: Binding(get: { selected }, set: { current = $0 })) {
            ForEach(display, id: \.first) { spread in
                ComicSpreadView(pages: pages, spread: spread, rtl: rtl) { fraction in
                    tap(fraction, list: list)
                }
                .tag(spread.first)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .onChange(of: selected) { value in
            let index = ComicLayout.spreadIndex(containing: value, in: list)
            let around = [index - 1, index + 1, index + 2].filter { list.indices.contains($0) }.flatMap { list[$0].pages }
            pages.prefetch(around)
            if index == list.count - 1, list.count > 1, !finishShown, book.status != .finished {
                finishShown = true
                showFinish = true
            }
        }
    }

    private func tap(_ fraction: Double, list: [ComicSpread]) {
        guard let delta = ComicLayout.step(forTapAtFraction: fraction, rtl: rtl) else {
            withAnimation(.easeInOut(duration: 0.18)) { chrome.toggle() }
            return
        }
        let index = ComicLayout.spreadIndex(containing: current, in: list) + delta
        guard list.indices.contains(index) else { return }
        withAnimation { current = list[index].first }
    }

    private func chromeOverlay(_ pages: ComicPages) -> some View {
        VStack {
            HStack(spacing: 12) {
                Button {
                    Haptics.tap()
                    onClose()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 40, height: 40)
                }
                Text(book.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Menu {
                    Toggle("Manga (de derecha a izquierda)", isOn: $rtl)
                    Toggle("Página doble en horizontal", isOn: $double)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 17, weight: .regular))
                        .frame(width: 40, height: 40)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .background(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            Spacer()
            VStack(spacing: 6) {
                Slider(
                    value: Binding(get: { Double(current) }, set: { current = min(max(Int($0.rounded()), 0), max(pages.count - 1, 0)) }),
                    in: 0...Double(max(pages.count - 1, 1)),
                    step: 1
                )
                .tint(.white)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                Text("\(current + 1) de \(pages.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
            .padding(.top, 10)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        }
    }

    private func open() async {
        guard let opened = try? await ReadiumEngine.open(library.fileURL(for: book)) else {
            failed = true
            return
        }
        let loaded = ComicPages(publication: opened.publication)
        guard loaded.count > 0 else {
            failed = true
            return
        }
        let stored = library.state.book(id: book.id)
        let startPage = ComicLayout.page(fromLocator: stored?.locator, count: loaded.count) ?? 0
        let localDate = stored?.lastOpenedAt
        current = startPage
        pages = loaded
        library.markOpened(book.id)
        startSession()
        await adoptRemote(count: loaded.count, startPage: startPage, localDate: localDate)
    }

    private func adoptRemote(count: Int, startPage: Int, localDate: Date?) async {
        guard sync.isConfigured else { return }
        guard case .found(let remote) = await sync.remoteResult(for: book, file: library.fileURL(for: book)) else { return }
        guard current == startPage, let target = ComicLayout.remotePage(
            progress: remote.progress,
            percentage: remote.percentage,
            count: count,
            fromOtherDevice: remote.deviceID != sync.deviceID,
            remoteDate: remote.timestamp,
            localDate: localDate,
            localPage: startPage
        ) else { return }
        current = target
        let device = remote.device.isEmpty ? "otro dispositivo" : remote.device
        withAnimation { notice = "Continúas en la página \(target + 1), donde lo dejaste en \(device)" }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        withAnimation { notice = nil }
    }

    private func pushProgress(force: Bool) {
        guard let pages, sync.isConfigured else { return }
        let percentage = ComicLayout.progress(page: current, count: pages.count)
        guard sync.shouldPush(progress: percentage, force: force) else { return }
        let page = current
        let book = book
        let file = library.fileURL(for: book)
        let sync = sync
        Task { _ = await sync.push(book: book, file: file, progress: ComicLayout.locator(page: page), percentage: percentage) }
    }

    private func saveProgress() {
        guard let pages else { return }
        library.recordProgress(
            id: book.id,
            progress: ComicLayout.progress(page: current, count: pages.count),
            locator: ComicLayout.locator(page: current)
        )
        sessions.activity()
        pushProgress(force: false)
    }

    private func startSession() {
        guard pages != nil, !sessionOpen else { return }
        sessionOpen = true
        let document = sync.documentID(for: book, file: library.fileURL(for: book)) ?? book.id
        sessions.begin(bookID: book.id, document: document)
    }

    private func finishSession() {
        guard sessionOpen else { return }
        sessionOpen = false
        pushProgress(force: true)
        sessions.end()
        let sessions = sessions
        let sync = sync
        Task { await sessions.uploadPending(sync: sync) }
    }
}
#endif
