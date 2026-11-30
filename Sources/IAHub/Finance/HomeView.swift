#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit

private struct HomeLoadKey: Hashable {
    let range: HomeRange
    let revision: Int
}

private enum HomeSheet: Identifiable {
    case newTransaction
    case report
    case cashflow(HomeRange)
    case settings
    case property
    case payment(RecurringItem)

    var id: String {
        switch self {
        case .newTransaction: return "new"
        case .report: return "report"
        case .cashflow: return "cashflow"
        case .settings: return "settings"
        case .property: return "property"
        case .payment(let item): return "payment-" + item.id
        }
    }
}

struct HomeView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model: HomeViewModel
    @AppStorage("finance.hidden") private var hidden = false
    @State private var sheet: HomeSheet?
    @State private var cashflowPage: HomeRange?
    @State private var showRecurring = false
    @State private var payingId: String?
    @State private var actionError: String?
    @Environment(\.financeWide) private var wide
    @AppStorage("finance.dashboard") private var showDashboard = false

    let webURL: URL
    let onClose: () -> Void
    let onOpenWeb: () -> Void
    let onOpenBudgets: () -> Void
    let onExpired: () -> Void

    init(
        store: FinanceStore,
        webURL: URL,
        onClose: @escaping () -> Void,
        onOpenWeb: @escaping () -> Void,
        onOpenBudgets: @escaping () -> Void,
        onExpired: @escaping () -> Void
    ) {
        self.store = store
        self.webURL = webURL
        _model = StateObject(wrappedValue: HomeViewModel(client: store.client, onUnauthorized: onExpired))
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
        self.onOpenBudgets = onOpenBudgets
        self.onExpired = onExpired
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let snapshot = model.snapshot {
                        content(snapshot)
                    } else if let message = model.errorMessage {
                        errorCard(message)
                    } else {
                        skeleton
                    }
                    if model.snapshot != nil, let message = model.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(FinanceStyle.expense)
                    }
                    ErrorLine(message: actionError)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .animation(.easeInOut(duration: 0.4), value: model.snapshot)
                .pageColumn(mobile: FinanceLayout.mobileColumn, web: FinanceLayout.webColumn)
            }
            .refreshable { await model.load(range: store.homeRange, revision: store.revision, force: true) }
        }
        .overlay {
            if wide, let range = cashflowPage {
                CashflowScreen(
                    store: store,
                    range: range,
                    onClose: { withAnimation(.easeInOut(duration: 0.2)) { cashflowPage = nil } },
                    onOpenMovements: { movements in
                        cashflowPage = nil
                        store.openHistory(movements)
                    }
                )
                .transition(.opacity)
            }
        }
        .onChange(of: wide) { value in
            if !value { cashflowPage = nil }
        }
        .overlay(alignment: .bottomTrailing) { timingLabel }
        .onChange(of: model.isLoading) { value in store.homeLoading = value }
        .task(id: HomeLoadKey(range: store.homeRange, revision: store.revision)) {
            await model.primeFromCache(range: store.homeRange)
            await model.load(range: store.homeRange, revision: store.revision)
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .newTransaction:
                TransactionFormView(store: store)
            case .report:
                ReportView(store: store)
            case .cashflow(let range):
                CashflowScreen(store: store, range: range) { movements in
                    sheet = nil
                    store.openHistory(movements)
                }
            case .settings:
                SettingsView(store: store, webURL: webURL, onOpenWeb: onOpenWeb, onClose: onClose)
            case .property:
                PropertyView(store: store)
            case .payment(let recurring):
                RecurringPaymentSheet(store: store, item: recurring)
            }
        }
        .fullScreenCover(isPresented: $showRecurring) {
            RecurringView(store: store) { showRecurring = false }
        }
    }

    @ViewBuilder
    private func content(_ snapshot: HomeSnapshot) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 16) {
                patrimonyCard(snapshot, stretch: true).staggerIn(0)
                ActivityCard(data: snapshot.activity, stretch: true).staggerIn(1)
            }
            .fixedSize(horizontal: false, vertical: true)
            alertsCard(snapshot)
            recurringCard(snapshot).staggerIn(2)
            SummaryRow(totals: snapshot.totals, hidden: hidden, rangeLabel: snapshot.range.summaryLabel).staggerIn(4)
            dashboardBlock(snapshot).staggerIn(5)
        } else {
            patrimonyCard(snapshot, stretch: false).staggerIn(0)
            alertsCard(snapshot)
            recurringCard(snapshot).staggerIn(2)
            rangePicker
            ActivityCard(data: snapshot.activity).staggerIn(3)
            SummaryRow(totals: snapshot.totals, hidden: hidden, rangeLabel: snapshot.range.summaryLabel).staggerIn(4)
            dashboardBlock(snapshot).staggerIn(5)
        }
    }

    @ViewBuilder
    private var skeleton: some View {
        if wide {
            HStack(alignment: .top, spacing: 16) {
                SkeletonCard(height: 280)
                SkeletonCard(height: 280)
            }
            SkeletonCard(height: 150)
            SkeletonCard(height: 110)
        } else {
            SkeletonCard(height: 270)
            SkeletonCard(height: 170)
            SkeletonCard(height: 230)
            SkeletonCard(height: 110)
        }
    }

    @ViewBuilder
    private var timingLabel: some View {
        if let millis = model.lastLoadMillis {
            Text(model.fromCache ? "caché" : "\(millis) ms")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Palette.textTertiary)
                .padding(8)
                .allowsHitTesting(false)
        } else if model.fromCache {
            Text("caché")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Palette.textTertiary)
                .padding(8)
                .allowsHitTesting(false)
        }
    }

    private func openCashflow() {
        if wide {
            withAnimation(.easeInOut(duration: 0.2)) { cashflowPage = store.homeRange }
        } else {
            sheet = .cashflow(store.homeRange)
        }
    }

    @ViewBuilder
    private func dashboardBlock(_ snapshot: HomeSnapshot) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { showDashboard.toggle() }
        } label: {
            HStack {
                CaptionLabel(text: "Dashboard")
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .light))
                    .foregroundStyle(Palette.textTertiary)
                    .rotationEffect(.degrees(showDashboard ? 180 : 0))
            }
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if showDashboard {
            CashflowCard(
                store: store,
                range: store.homeRange,
                onDetail: { openCashflow() },
                onOpenMovements: { store.openHistory($0) }
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
            DashboardSection(snapshot: snapshot, hidden: hidden)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func patrimonyCard(_ snapshot: HomeSnapshot, stretch: Bool) -> some View {
        PatrimonyCard(
            patrimony: snapshot.patrimony,
            reserve: snapshot.reserve,
            hidden: hidden,
            stretch: stretch
        ) { sheet = .property }
    }

    @ViewBuilder
    private func alertsCard(_ snapshot: HomeSnapshot) -> some View {
        if !snapshot.budgetAlerts.isEmpty {
            BudgetAlertsCard(alerts: snapshot.budgetAlerts, onOpen: onOpenBudgets)
        }
    }

    @ViewBuilder
    private func recurringCard(_ snapshot: HomeSnapshot) -> some View {
        if let summary = snapshot.recurringSummary {
            RecurringCard(
                summary: summary,
                today: snapshot.today,
                payingId: payingId,
                onOpenAll: { showRecurring = true },
                onSelect: { sheet = .payment($0) },
                onPay: { pay($0) }
            )
        }
    }

    private func pay(_ item: RecurringItem) {
        guard payingId == nil else { return }
        payingId = item.id
        actionError = nil
        Task {
            defer { payingId = nil }
            do {
                try await store.client.registerPayment(.quick(item: item, today: Day.today()))
                store.didMutate()
            } catch let error as FinanceError {
                actionError = error.errorDescription
            } catch {
                actionError = "No se pudo registrar el pago."
            }
        }
    }

    private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private static let longDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE, d 'de' MMMM 'de' yyyy"
        return f
    }()

    static func longDate() -> String {
        longDateFormatter.string(from: Date())
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            headerButton("chevron.left", label: "Volver al hub", action: onClose)
            VStack(alignment: .leading, spacing: 2) {
                if wide {
                    Text("Hey there, Andia")
                        .pageTitleStyle(size: 26)
                        .lineLimit(1)
                    Text(HomeView.longDate())
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                } else {
                    BrandMark(size: 16)
                    Text("Hey there, Andia")
                        .pageTitleStyle(size: 21)
                        .lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            headerButton("plus", label: "Nuevo movimiento") { sheet = .newTransaction }
            headerButton("chart.bar", label: "Reporte mensual") { sheet = .report }
            headerButton(hidden ? "eye.slash" : "eye", label: hidden ? "Mostrar importes" : "Ocultar importes") { hidden.toggle() }
            headerButton("gearshape", label: "Ajustes") { sheet = .settings }
        }
        .padding(.top, 8)
    }

    private var rangePicker: some View {
        HStack(spacing: 20) {
            ForEach(HomeRange.mobileCases) { item in
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.15)) { store.homeRange = item }
                } label: {
                    DotTab(title: item.label, selected: item == store.homeRange, loading: model.isLoading, flexible: false)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 10) {
            Text(message).font(.subheadline).multilineTextAlignment(.center)
            Button("Reintentar") {
                Task { await model.load(range: store.homeRange, revision: store.revision, force: true) }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .glassCard()
    }
}

struct DonutView: View {
    let slices: [(value: Double, color: Color)]

    private struct Arc: Identifiable {
        let id: Int
        let start: CGFloat
        let end: CGFloat
        let color: Color
    }

    private var arcs: [Arc] {
        let positives = slices.filter { $0.value > 0 }
        let total = positives.reduce(0) { $0 + $1.value }
        guard total > 0 else { return [] }
        let gap: CGFloat = positives.count > 1 ? 0.012 : 0
        var offset: CGFloat = 0
        var result: [Arc] = []
        for (index, slice) in positives.enumerated() {
            let fraction = CGFloat(slice.value / total)
            result.append(Arc(id: index, start: offset, end: max(offset + fraction - gap, offset), color: slice.color))
            offset += fraction
        }
        return result
    }

    var body: some View {
        ZStack {
            Circle().stroke(Palette.soft, lineWidth: 11)
            ForEach(arcs) { arc in
                Circle()
                    .trim(from: arc.start, to: arc.end)
                    .stroke(arc.color, style: StrokeStyle(lineWidth: 11, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(5.5)
    }
}

struct PatrimonyCard: View {
    let patrimony: Patrimony
    let reserve: Double?
    let hidden: Bool
    var stretch = false
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    CaptionLabel(text: "Patrimonio")
                    Spacer()
                    Text(Money.format(patrimony.total, hidden: hidden))
                        .contentTransition(.numericText())
                        .font(.system(size: 26, weight: .bold))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }

                HStack(spacing: 16) {
                    DonutView(slices: [
                        (value: max(patrimony.liquid, 0), color: FinanceStyle.liquid),
                        (value: max(patrimony.investment, 0), color: FinanceStyle.investment),
                    ])
                    .frame(width: 64, height: 64)
                    VStack(spacing: 10) {
                        row("Líquido", patrimony.liquid, patrimony.liquidPercent, FinanceStyle.liquid)
                        row("Inversión", patrimony.investment, patrimony.investmentPercent, FinanceStyle.investment)
                    }
                }

                Hairline()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reserva disponible").font(.caption)
                        Text("Líquido menos recurrentes pendientes este mes")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    Text(reserve.map { Money.format($0, hidden: hidden) } ?? "—")
                        .font(.system(size: 16, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle((reserve ?? 0) < 0 ? FinanceStyle.expense : Palette.textPrimary)
                }

                Hairline()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Piso").font(.caption)
                        Text("Aportado, aparte del dinero")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Money.format(patrimony.propertyPaid, hidden: hidden))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.textSecondary)
                        if let remaining = patrimony.propertyRemaining {
                            Text("Quedan " + Money.format(remaining, hidden: hidden))
                                .font(.system(size: 10))
                                .monospacedDigit()
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: stretch ? CGFloat.infinity : nil, alignment: .topLeading)
            .contentShape(Rectangle())
            .glassCard()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ver patrimonio")
    }

    private func row(_ title: String, _ value: Double, _ percent: Double, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(title).font(.subheadline).foregroundStyle(Palette.textSecondary)
            Text(String(format: "%.0f%%", percent)).font(.system(size: 10)).foregroundStyle(Palette.textTertiary)
            Spacer()
            Text(Money.format(value, hidden: hidden))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }
}

struct BudgetAlertsCard: View {
    let alerts: [Budget]
    let onOpen: () -> Void

    var body: some View {
        let worst: BudgetLevel = alerts.contains { $0.level == .over } ? .over : .warn
        return Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.caption.weight(.light))
                        .foregroundStyle(BudgetStyle.color(worst))
                    CaptionLabel(text: "Presupuestos · \(alerts.count) en alerta")
                }
                ForEach(Array(alerts.prefix(3)), id: \.identity) { budget in
                    HStack {
                        Text(budget.title).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
                        Spacer()
                        Text("\(BudgetRules.percent(budget.progress))%")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(BudgetStyle.color(budget.level))
                    }
                }
                if alerts.count > 3 {
                    Text("y \(alerts.count - 3) más").font(.system(size: 10)).foregroundStyle(Palette.textTertiary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .glassCard()
        }
        .buttonStyle(.plain)
    }
}

struct SummaryRow: View {
    let totals: Totals
    let hidden: Bool
    let rangeLabel: String

    @Environment(\.financeWide) private var wide

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: "Resumen · " + rangeLabel)
            HStack(alignment: .top, spacing: 12) {
                cell("Ingresos", "arrow.up.right", "+", totals.income, FinanceStyle.income)
                cell("Gastos", "arrow.down.right", "−", totals.expense, FinanceStyle.expense)
                cell(
                    "Neto",
                    "chart.line.uptrend.xyaxis",
                    totals.net >= 0 ? "+" : "−",
                    abs(totals.net),
                    totals.net >= 0 ? FinanceStyle.income : FinanceStyle.expense
                )
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func cell(_ title: String, _ symbol: String, _ sign: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .light))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Text(hidden ? Money.format(value, hidden: true) : sign + Money.format(value))
                .contentTransition(.numericText())
                .font(.system(size: wide ? 20 : 16, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ActivityCard: View {
    let data: ActivityChartData
    var stretch = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(data.title).font(.subheadline.weight(.semibold))
                Spacer()
                legend(FinanceStyle.income, "Ingresos")
                legend(FinanceStyle.expense, "Gastos")
            }
            Chart {
                ForEach(data.buckets) { bucket in
                    BarMark(x: .value("Periodo", bucket.key), y: .value("Importe", bucket.income), width: .ratio(0.86))
                        .cornerRadius(7)
                        .foregroundStyle(FinanceStyle.income)
                        .position(by: .value("Tipo", "Ingresos"))
                        .opacity(opacity(bucket))
                    BarMark(x: .value("Periodo", bucket.key), y: .value("Importe", bucket.expense), width: .ratio(0.86))
                        .cornerRadius(7)
                        .foregroundStyle(FinanceStyle.expense)
                        .position(by: .value("Tipo", "Gastos"))
                        .opacity(opacity(bucket))
                }
            }
            .chartXAxis {
                AxisMarks(values: data.buckets.map(\.key)) { value in
                    AxisValueLabel {
                        if let key = value.as(String.self), let bucket = data.buckets.first(where: { $0.key == key }) {
                            Text(bucket.label).font(.caption2)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .revealOnAppear(.vertical)
            .frame(height: 170)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: stretch ? CGFloat.infinity : nil, alignment: .topLeading)
        .glassCard()
    }

    private func opacity(_ bucket: ActivityBucket) -> Double {
        guard let highlight = data.highlightKey else { return 0.9 }
        return bucket.key == highlight ? 0.9 : 0.6
    }


    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.caption2).foregroundStyle(Palette.textSecondary)
        }
    }
}

struct RecentCard: View {
    let snapshot: HomeSnapshot
    let hidden: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Últimos movimientos")
                .font(.subheadline.weight(.semibold))
                .padding(.bottom, 8)
            if snapshot.recent.isEmpty {
                Text("No hay movimientos en este periodo.")
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
            }
            ForEach(snapshot.recent) { tx in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(for: tx)).font(.subheadline).lineLimit(1)
                        Text(dateLabel(tx.day)).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    Text(amount(tx))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(color(tx))
                }
                .padding(.vertical, 8)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func title(for tx: FinanceTransaction) -> String {
        if let note = tx.note, !note.isEmpty { return note }
        if let name = snapshot.categoryName(for: tx.categoryId) { return name }
        return tx.type == "transfer" ? "Transferencia" : "Movimiento"
    }

    private func amount(_ tx: FinanceTransaction) -> String {
        let value = Money.format(abs(tx.amount), currency: tx.currency, hidden: hidden)
        if hidden { return value }
        switch tx.type {
        case "expense": return "−" + value
        case "income": return "+" + value
        case "adjustment": return (tx.amount < 0 ? "−" : "+") + value
        default: return value
        }
    }

    private func color(_ tx: FinanceTransaction) -> Color {
        switch tx.type {
        case "expense": return FinanceStyle.expense
        case "income": return FinanceStyle.income
        case "adjustment": return tx.amount < 0 ? FinanceStyle.expense : FinanceStyle.income
        default: return Palette.textSecondary
        }
    }

    private func dateLabel(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return "\(day.day) \(Day.shortMonthNames[day.month - 1])"
    }
}
#endif
