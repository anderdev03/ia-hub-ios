#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import FinanceKit

enum CashflowMode: Hashable {
    case sankey
    case bars
}

private struct CashflowCrumb: Equatable {
    let key: String
    let name: String
    let nodeId: String
}

private struct CashflowPending {
    let direction: MorphDirection
    let targetId: String?
    let started: Date
}

private struct CashflowMorph {
    let direction: MorphDirection
    let old: CashflowReport
    let oldLayout: SankeyLayout
    let shift: Double
    let anchorId: String
    let anchor: MorphRect
    let oldFocus: CashflowFocus?
    var new: CashflowReport?
    var newLayout: SankeyLayout?
    var targetId: String?
    var target: MorphRect?
    var pre: Double = 0
}

private struct CashflowLoadKey: Equatable {
    let query: CashflowQuery
    let revision: Int
}

private struct MorphLayer: View, Animatable {
    var progress: Double
    let morph: CashflowMorph
    let hidden: Bool
    let size: CGSize

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var frame: MorphFrame {
        guard morph.new != nil else { return ZoomMorph.pre(progress, direction: morph.direction, anchor: morph.anchor) }
        return ZoomMorph.frame(progress, pre: morph.pre, direction: morph.direction, from: morph.anchor, to: morph.target)
    }

    var body: some View {
        let current = frame
        let oldPainter = SankeyPainter(report: morph.old, layout: morph.oldLayout, focus: morph.oldFocus, hidden: hidden, zoomable: true)
        let newPainter: SankeyPainter? = morph.new.flatMap { report in
            morph.newLayout.map { SankeyPainter(report: report, layout: $0, focus: nil, hidden: hidden, zoomable: true) }
        }
        let oldColor: Color = morph.old.node(morph.anchorId).map { CashflowColors.color($0) } ?? Palette.textTertiary
        let newColor: Color = morph.targetId.flatMap { morph.new?.node($0) }.map { CashflowColors.color($0) } ?? oldColor
        return Canvas { context, _ in
            var old = context
            old.translateBy(x: CGFloat(-morph.shift), y: 0)
            let anchorEnd: Double = morph.anchor.maxX + morph.shift
            let oldCut: Double = anchorEnd + (morph.oldLayout.width - anchorEnd) * current.oldReach
            oldPainter.draw(in: &old, skipBar: morph.anchorId, cutoff: current.oldReach < 1 ? oldCut : nil, opacity: current.oldOpacity)
            if let newPainter, let layout = morph.newLayout {
                var fresh = context
                var cut: Double?
                if let target = morph.target, current.newReach < 1 {
                    cut = target.maxX + (layout.width - target.maxX) * current.newReach
                }
                newPainter.draw(in: &fresh, skipBar: morph.target == nil ? nil : morph.targetId, cutoff: cut, opacity: current.newOpacity)
            }
            let rect = CGRect(x: current.bar.x, y: current.bar.y, width: current.bar.w, height: current.bar.h)
            let shape = Path(roundedRect: rect, cornerRadius: Tokens.Radius.xxs)
            let oldAlpha: Double = (1 - current.barBlend) * current.barOpacity
            let newAlpha: Double = current.barBlend * current.barOpacity
            if oldAlpha > 0.001 { context.fill(shape, with: .color(oldColor.opacity(oldAlpha))) }
            if newAlpha > 0.001 { context.fill(shape, with: .color(newColor.opacity(newAlpha))) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

struct ProposedWidthLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(.unspecified)
        let width = proposal.width ?? ideal.width
        let height = child.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

struct CashflowExplorer: View {
    @ObservedObject var store: FinanceStore
    let period: CashflowPeriod
    var mode: CashflowMode = .sankey
    var onReport: ((CashflowReport?, Bool) -> Void)?
    var onOpenMovements: ((CashflowMovements) -> Void)?

    @AppStorage("finance.cashflow") private var settingsRaw = ""
    @AppStorage("finance.hidden") private var hidden = false
    @State private var trail: [CashflowCrumb] = []
    @State private var report: CashflowReport?
    @State private var loading = true
    @State private var failed = false
    @State private var showFilters = false
    @State private var pending: CashflowPending?
    @State private var morph: CashflowMorph?
    @State private var progress = 0.0
    @State private var transition = 0
    @State private var scroll = CashflowScrollBox()
    @State private var stageWidth: CGFloat = 0

    private var settings: CashflowSettings { CashflowSettings.decode(settingsRaw) }

    private var activeAccountIds: [String] { store.activeAccounts.map(\.id) }

    private var query: CashflowQuery {
        CashflowQuery(
            period: period,
            settings: settings,
            accounts: settings.includedAccounts(active: activeAccountIds),
            focus: trail.last?.key
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            controls
            if !trail.isEmpty { breadcrumb }
            stage
        }
        .task(id: CashflowLoadKey(query: query, revision: store.revision)) { await load(query) }
        .onChange(of: period) { _ in trail = [] }
        .sheet(isPresented: $showFilters) {
            CashflowFiltersSheet(store: store, settings: settings) { update($0) }
        }
    }

    private func update(_ next: CashflowSettings) {
        settingsRaw = next.encoded
        trail = []
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Agrupar por", selection: Binding(
                        get: { settings.groupBy },
                        set: { value in
                            var next = settings
                            next.groupBy = value
                            update(next)
                        }
                    )) {
                        ForEach(CashflowGroupBy.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(settings.groupBy.label)
                            .hubFont(\.caption, weight: .medium)
                        Image(systemName: "chevron.up.chevron.down")
                            .hubFont(\.micro, weight: .medium)
                    }
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.soft))
                }
                .accessibilityLabel("Agrupar por")
                Spacer(minLength: 8)
                SoftChip(
                    title: settings.filterCount > 0 ? "Filtros · \(settings.filterCount)" : "Filtros",
                    systemImage: "slider.horizontal.3",
                    selected: settings.filterCount > 0
                ) { showFilters = true }
            }
            SoftSegmented(
                options: CashflowSide.allCases.map { (side: CashflowSide) -> (key: CashflowSide, label: String) in (key: side, label: side.label) },
                selection: Binding(
                    get: { settings.view },
                    set: { value in
                        var next = settings
                        next.view = value
                        update(next)
                    }
                )
            )
            .frame(maxWidth: 260)
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            Button {
                zoomOut(trail.count - 1)
            } label: {
                Image(systemName: "chevron.left")
                    .hubFont(\.caption, weight: .medium)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Palette.soft))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Volver")
            Button("Todo") { zoomOut(0) }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.textSecondary)
                .padding(.horizontal, 4)
            ForEach(trail.indices, id: \.self) { index in
                Image(systemName: "chevron.right")
                    .hubFont(\.micro, weight: .medium)
                    .foregroundStyle(Palette.textTertiary)
                if index == trail.count - 1 {
                    Text(trail[index].name)
                        .fontWeight(.medium)
                        .padding(.horizontal, 4)
                } else {
                    Button(trail[index].name) { zoomOut(index + 1) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 4)
                }
            }
        }
        .font(.caption)
        .lineLimit(1)
        .transition(.opacity)
    }

    private var stage: some View {
        VStack(spacing: 0) {
            WidthProbe { value in if value != stageWidth { stageWidth = value } }
            ProposedWidthLayout {
                ZStack(alignment: .topLeading) {
                    content
                        .opacity(morph == nil ? 1 : 0)
                    if let morph {
                        MorphLayer(
                            progress: progress,
                            morph: morph,
                            hidden: hidden,
                            size: CGSize(width: stageWidth, height: SankeyConfig.height(for: morph.new ?? morph.old))
                        )
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .frame(width: stageWidth > 0 ? stageWidth : nil, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .clipped()
        }
    }

    private func levelLayout(_ report: CashflowReport) -> SankeyLayout {
        let height = SankeyConfig.height(for: report)
        let carousel = SankeyCarousel.make(boxWidth: Double(stageWidth), columns: report.columnSizes.count)
        return SankeyLayout.make(
            report,
            width: carousel?.width ?? Double(stageWidth),
            height: height,
            config: SankeyConfig(margin: carousel == nil ? .desktop : .mobile)
        )
    }

    @ViewBuilder
    private var content: some View {
        if failed {
            Text("No se pudo cargar el flujo")
                .font(.subheadline)
                .foregroundStyle(FinanceStyle.expense)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        } else if let report {
            if report.nodes.isEmpty {
                Text("Sin movimientos en este periodo con estos filtros.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textTertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
            } else {
                Group {
                    if mode == .bars {
                        CashflowBarsView(report: report, hidden: hidden)
                            .frame(maxWidth: 560)
                            .frame(maxWidth: .infinity)
                    } else {
                        CashflowSankeyView(
                            report: report,
                            hidden: hidden,
                            scroll: scroll,
                            onZoom: { node, rect in zoomIn(node, rect: rect) },
                            onOpen: { node in open(node) }
                        )
                        .id(report)
                    }
                }
                .opacity(loading && morph == nil && pending == nil ? 0.6 : 1)
                .animation(.easeInOut(duration: 0.2), value: loading)
            }
        } else {
            RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous)
                .fill(Palette.soft)
                .frame(height: 320)
                .modifier(ShimmerModifier())
        }
    }

    private func zoomIn(_ node: CashflowNode, rect: MorphRect) {
        guard let zoom = node.zoom else { return }
        pending = CashflowPending(direction: .into, targetId: nil, started: Date())
        startMorph(.into, anchorId: node.id, anchor: rect, focus: .node(node.id))
        withAnimation(.easeInOut(duration: 0.2)) {
            trail.append(CashflowCrumb(key: zoom, name: node.name, nodeId: node.id))
        }
    }

    private func zoomOut(_ depth: Int) {
        guard depth < trail.count, depth >= 0 else { return }
        Haptics.selection()
        let back = trail[depth]
        pending = CashflowPending(direction: .outOf, targetId: back.nodeId, started: Date())
        if let current = report, let focus = current.nodes.first(where: { $0.kind == .focus }) {
            let layout = levelLayout(current)
            if let frame = layout.node(focus.id) {
                startMorph(.outOf, anchorId: focus.id, anchor: MorphRect(frame, shift: currentShift(current)), focus: nil)
            }
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            trail = Array(trail.prefix(depth))
        }
    }

    private func open(_ node: CashflowNode) {
        guard let movements = CashflowMovements.make(node: node, period: period, focus: trail.last?.key) else { return }
        onOpenMovements?(movements)
    }

    private func load(_ query: CashflowQuery) async {
        loading = true
        failed = false
        onReport?(report, true)
        do {
            let data = try await store.client.cashflowReport(query)
            if Task.isCancelled { return }
            apply(data)
        } catch {
            if Task.isCancelled { return }
            pending = nil
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { morph = nil }
            failed = true
        }
        loading = false
        onReport?(report, false)
    }

    private func currentShift(_ report: CashflowReport) -> Double {
        SankeyCarousel.make(boxWidth: Double(stageWidth), columns: report.columnSizes.count) == nil ? 0 : scroll.x
    }

    private func startMorph(_ direction: MorphDirection, anchorId: String, anchor: MorphRect, focus: CashflowFocus?) {
        guard mode == .sankey, let old = report, !old.nodes.isEmpty, stageWidth > 0 else { return }
        transition += 1
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            morph = CashflowMorph(
                direction: direction,
                old: old,
                oldLayout: levelLayout(old),
                shift: currentShift(old),
                anchorId: anchorId,
                anchor: anchor,
                oldFocus: focus
            )
            progress = 0
        }
        DispatchQueue.main.async {
            withAnimation(.linear(duration: ZoomMorph.preDuration)) { progress = 1 }
        }
    }

    private func apply(_ data: CashflowReport) {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        guard let move = pending, var next = morph, mode == .sankey, stageWidth > 0, !data.nodes.isEmpty else {
            pending = nil
            withTransaction(quiet) { morph = nil }
            report = data
            return
        }
        pending = nil
        let layout = levelLayout(data)
        let targetId: String? = move.direction == .into
            ? data.nodes.first(where: { $0.kind == .focus })?.id
            : move.targetId.flatMap { id in data.node(id) == nil ? nil : id }
        next.new = data
        next.newLayout = layout
        next.targetId = targetId
        next.target = targetId.flatMap { layout.node($0) }.map { MorphRect($0) }
        next.pre = ZoomMorph.preProgress(elapsed: Date().timeIntervalSince(move.started))
        withTransaction(quiet) {
            morph = next
            progress = 0
            report = data
        }
        transition += 1
        let current = transition
        DispatchQueue.main.async {
            withAnimation(.linear(duration: ZoomMorph.duration)) { progress = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + ZoomMorph.duration + 0.05) {
            guard transition == current else { return }
            withTransaction(quiet) { morph = nil }
        }
    }
}

struct CashflowBarsView: View {
    let report: CashflowReport
    let hidden: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 12) {
                CaptionLabel(text: "Entradas")
                ForEach(report.sources) { row($0) }
            }
            VStack(alignment: .leading, spacing: 12) {
                CaptionLabel(text: "Salidas")
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(report.groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            row(group)
                            ForEach(report.children(of: group.id)) { row($0, sub: true) }
                        }
                    }
                    if let savings = report.savingsNode { row(savings) }
                }
            }
        }
    }

    private func row(_ node: CashflowNode, sub: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(node.name)
                    .font(sub ? .caption : .subheadline)
                    .foregroundStyle(sub ? Palette.textSecondary : Palette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(Money.format(node.value, hidden: hidden))
                    .font(sub ? .caption : .subheadline)
                    .monospacedDigit()
                Text(Cashflow.formatPct(node.pct))
                    .hubFont(\.micro, digits: true)
                    .foregroundStyle(Palette.textTertiary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.soft)
                    Capsule()
                        .fill(CashflowColors.color(node))
                        .opacity(sub ? 0.7 : 1)
                        .frame(width: proxy.size.width * min(max(node.pct, 0), 100) / 100)
                }
            }
            .frame(height: sub ? 4 : 6)
        }
        .padding(.leading, sub ? 16 : 0)
    }
}

struct CashflowFiltersSheet: View {
    @ObservedObject var store: FinanceStore
    let settings: CashflowSettings
    let onChange: (CashflowSettings) -> Void

    @State private var draft: CashflowSettings

    init(store: FinanceStore, settings: CashflowSettings, onChange: @escaping (CashflowSettings) -> Void) {
        self.store = store
        self.settings = settings
        self.onChange = onChange
        _draft = State(initialValue: settings)
    }

    private var roots: [FinanceCategory] { store.categories.filter { $0.parentCategoryId == nil } }

    private func apply(_ next: CashflowSettings) {
        Haptics.selection()
        draft = next
        onChange(next)
    }

    var body: some View {
        FormSheet {
            VStack(alignment: .leading, spacing: 22) {
                section("Vivienda") {
                    SoftChip(title: "Excluir movimientos de la vivienda", selected: draft.excludeProperty) {
                        var next = draft
                        next.excludeProperty.toggle()
                        apply(next)
                    }
                }
                section("Categorías") {
                    FlowLayout(hSpacing: 6, vSpacing: 6) {
                        ForEach(roots) { category in
                            SoftChip(title: category.name, selected: !draft.exclude.contains(category.id)) {
                                apply(draft.togglingCategory(category.id))
                            }
                        }
                    }
                }
                if store.activeAccounts.count > 1 {
                    section("Cuentas") {
                        FlowLayout(hSpacing: 6, vSpacing: 6) {
                            ForEach(store.activeAccounts) { account in
                                SoftChip(title: account.name, selected: !draft.hiddenAccounts.contains(account.id)) {
                                    apply(draft.togglingAccount(account.id, active: store.activeAccounts.map(\.id)))
                                }
                            }
                        }
                    }
                }
                if draft.filterCount > 0 {
                    Button("Quitar filtros") { apply(draft.cleared) }
                        .font(.caption)
                        .foregroundStyle(Palette.accent)
                        .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CaptionLabel(text: title)
            content()
        }
    }
}

struct CashflowCard: View {
    @ObservedObject var store: FinanceStore
    let range: HomeRange
    let onDetail: () -> Void
    let onOpenMovements: (CashflowMovements) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Flujo del dinero").font(.subheadline.weight(.medium))
                    Text(range.summaryLabel).hubFont(\.caption2).foregroundStyle(Palette.textTertiary)
                }
                Spacer(minLength: 8)
                Button(action: onDetail) {
                    HStack(spacing: 3) {
                        Text("Ver detalle")
                        Image(systemName: "chevron.right").hubFont(\.micro, weight: .medium)
                    }
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                }
                .buttonStyle(.plain)
            }
            CashflowExplorer(
                store: store,
                period: CashflowPeriod.from(range: range, today: Day.today()),
                onOpenMovements: onOpenMovements
            )
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

struct CashflowScreen: View {
    @ObservedObject var store: FinanceStore
    let onOpenMovements: (CashflowMovements) -> Void
    let onClose: (() -> Void)?

    @AppStorage("finance.hidden") private var hidden = false
    @State private var range: HomeRange
    @State private var month: String
    @State private var mode: CashflowMode = .sankey
    @State private var report: CashflowReport?
    @State private var loading = true

    private let today = Day.today()

    init(
        store: FinanceStore,
        range: HomeRange,
        onClose: (() -> Void)? = nil,
        onOpenMovements: @escaping (CashflowMovements) -> Void
    ) {
        self.store = store
        self.onOpenMovements = onOpenMovements
        self.onClose = onClose
        let current = MonthKey.current(today: Day.today())
        if range == .lastMonth {
            _range = State(initialValue: .month)
            _month = State(initialValue: MonthKey.shift(current, by: -1))
        } else {
            _range = State(initialValue: range)
            _month = State(initialValue: current)
        }
    }

    private var currentMonth: String { MonthKey.current(today: today) }

    private var period: CashflowPeriod {
        range == .month ? .month(month) : CashflowPeriod.from(range: range, today: today)
    }

    var body: some View {
        container
            .onChange(of: store.homeRange) { value in
                if onClose != nil { select(value) }
            }
    }

    private func select(_ value: HomeRange) {
        withAnimation(.easeInOut(duration: 0.15)) {
            if value == .lastMonth {
                month = MonthKey.shift(currentMonth, by: -1)
                range = .month
            } else {
                if value == .month { month = currentMonth }
                range = value
            }
        }
    }

    @ViewBuilder
    private var container: some View {
        if onClose != nil {
            ZStack {
                HubBackground()
                ScrollView {
                    page
                        .padding(.horizontal, 16)
                        .padding(.bottom, 40)
                        .frame(maxWidth: 1020)
                        .frame(maxWidth: .infinity)
                }
            }
        } else {
            SheetContainer(title: "Flujo del dinero", headless: true) { page }
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            if onClose == nil { rangeBar }
            periodBar
            summary
            VStack(spacing: 12) {
                CashflowExplorer(
                    store: store,
                    period: period,
                    mode: mode,
                    onReport: { value, busy in
                        report = value
                        loading = busy
                    },
                    onOpenMovements: onOpenMovements
                )
                if mode == .sankey {
                    Text("Toca un grupo o una cuenta para hacer zoom · mantén pulsado para ver el detalle")
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .hubFont(\.body, weight: .light)
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Palette.soft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver a la Home")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Flujo del dinero").pageTitleStyle()
                Text("De dónde viene y a dónde va cada euro")
                    .font(.caption)
                    .foregroundStyle(Palette.textTertiary)
            }
            Spacer(minLength: 8)
            SoftSegmented(options: [(key: CashflowMode.sankey, label: "Flujo"), (key: CashflowMode.bars, label: "Barras")], selection: $mode)
                .frame(width: 128)
        }
    }

    private var rangeBar: some View {
        HStack(spacing: 0) {
            ForEach(HomeRange.mobileCases) { item in
                Button {
                    Haptics.selection()
                    select(item)
                } label: {
                    DotTab(title: item.label, selected: item == range, loading: loading && item == range)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var periodBar: some View {
        if range == .month {
            MonthBar(
                title: MonthKey.label(month),
                canGoForward: month < currentMonth,
                onBack: { month = MonthKey.shift(month, by: -1) },
                onForward: { month = MonthKey.shift(month, by: 1) }
            )
        } else {
            let bounds = range.bounds(today: today)
            Text(Cashflow.spanLabel(from: bounds.from, to: bounds.to))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let report {
            HStack(alignment: .top, spacing: 12) {
                total("Ingresos", report.income, color: Palette.textPrimary)
                total("Gastos", report.expense, color: Palette.textPrimary)
                VStack(alignment: .leading, spacing: 4) {
                    CaptionLabel(text: report.savings < 0 ? "Déficit" : "Ahorro")
                    amount(abs(report.savings), color: report.savings < 0 ? FinanceStyle.expense : Palette.textPrimary)
                    if let rate = report.savingsRate {
                        Text("\(Cashflow.formatPct(abs(rate))) de los ingresos")
                            .hubFont(\.micro, digits: true)
                            .foregroundStyle(Palette.textTertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .opacity(loading ? 0.6 : 1)
            .animation(.easeInOut(duration: 0.2), value: loading)
        } else {
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: Tokens.Radius.xxs).fill(Palette.soft).frame(width: 56, height: 10)
                        RoundedRectangle(cornerRadius: Tokens.Radius.xs).fill(Palette.soft).frame(width: 84, height: 20)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .modifier(ShimmerModifier())
        }
    }

    private func total(_ title: String, _ value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CaptionLabel(text: title)
            amount(value, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func amount(_ value: Double, color: Color) -> some View {
        Text(Money.format(value, hidden: hidden))
            .hubFont(\.headline, weight: .bold, digits: true)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}
#endif
