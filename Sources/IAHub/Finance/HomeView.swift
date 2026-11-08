#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit

private struct HomeLoadKey: Hashable {
    let range: HomeRange
    let revision: Int
}

struct HomeView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model: HomeViewModel
    @AppStorage("finance.hidden") private var hidden = false
    @State private var showNew = false

    let onClose: () -> Void
    let onOpenWeb: () -> Void
    let onLogout: () -> Void

    init(
        store: FinanceStore,
        onClose: @escaping () -> Void,
        onOpenWeb: @escaping () -> Void,
        onLogout: @escaping () -> Void
    ) {
        self.store = store
        _model = StateObject(wrappedValue: HomeViewModel(client: store.client, onUnauthorized: onLogout))
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
        self.onLogout = onLogout
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let snapshot = model.snapshot {
                        PatrimonyCard(patrimony: snapshot.patrimony, hidden: hidden)
                        rangePicker
                        SummaryRow(totals: snapshot.totals, hidden: hidden)
                        ActivityCard(data: snapshot.activity)
                        RecentCard(snapshot: snapshot, hidden: hidden)
                    } else if let message = model.errorMessage {
                        errorCard(message)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    }
                    if model.snapshot != nil, let message = model.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(FinanceStyle.expense)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.load() }
        }
        .task(id: HomeLoadKey(range: model.range, revision: store.revision)) { await model.load() }
        .sheet(isPresented: $showNew) { TransactionFormView(store: store) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Volver al hub")

            VStack(alignment: .leading, spacing: 2) {
                Text("Finance")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("Hey there, Andia")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { showNew = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nuevo movimiento")
            Button { hidden.toggle() } label: {
                Image(systemName: hidden ? "eye.slash" : "eye")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(hidden ? "Mostrar importes" : "Ocultar importes")

            Menu {
                Button(action: onOpenWeb) { Label("Abrir versión web", systemImage: "safari") }
                Button(role: .destructive, action: onLogout) { Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    private var rangePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeRange.allCases) { item in
                    Button { model.range = item } label: {
                        Text(item.label)
                            .font(.subheadline.weight(item == model.range ? .semibold : .regular))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .foregroundStyle(item == model.range ? Color.primary : Color.secondary)
                            .background(
                                Capsule().fill(item == model.range ? Color.primary.opacity(0.12) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .glassCapsule()
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 10) {
            Text(message).font(.subheadline).multilineTextAlignment(.center)
            Button("Reintentar") { Task { await model.load() } }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .glassCard()
    }
}

struct PatrimonyCard: View {
    let patrimony: Patrimony
    let hidden: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PATRIMONIO")
                .font(.caption2.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            Text(Money.format(patrimony.total, hidden: hidden))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            distributionBar

            VStack(spacing: 10) {
                row("Líquido", patrimony.liquid, FinanceStyle.liquid)
                row("Inversión", patrimony.investment, FinanceStyle.investment)
                if patrimony.propertyPaid > 0 || patrimony.propertyRemaining != nil {
                    row("Vivienda pagada", patrimony.propertyPaid, FinanceStyle.property)
                    if let remaining = patrimony.propertyRemaining {
                        row("Vivienda pendiente", remaining, FinanceStyle.property.opacity(0.5))
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var distributionBar: some View {
        GeometryReader { proxy in
            let total = max(patrimony.liquid, 0) + max(patrimony.investment, 0)
            let liquidShare = total > 0 ? max(patrimony.liquid, 0) / total : 0.5
            HStack(spacing: 3) {
                Capsule().fill(FinanceStyle.liquid)
                    .frame(width: max(proxy.size.width * liquidShare - 1.5, 6))
                Capsule().fill(FinanceStyle.investment)
            }
        }
        .frame(height: 8)
    }

    private func row(_ title: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text(Money.format(value, hidden: hidden))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }
}

struct SummaryRow: View {
    let totals: Totals
    let hidden: Bool

    var body: some View {
        HStack(spacing: 10) {
            cell("Ingresos", totals.income, FinanceStyle.income)
            cell("Gastos", totals.expense, FinanceStyle.expense)
            cell("Balance", totals.net, totals.net >= 0 ? FinanceStyle.income : FinanceStyle.expense)
        }
    }

    private func cell(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Money.format(value, hidden: hidden))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }
}

struct ActivityCard: View {
    let data: ActivityChartData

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
                    BarMark(x: .value("Periodo", bucket.key), y: .value("Importe", bucket.income))
                        .foregroundStyle(FinanceStyle.income)
                        .position(by: .value("Tipo", "Ingresos"))
                        .opacity(opacity(bucket))
                    BarMark(x: .value("Periodo", bucket.key), y: .value("Importe", bucket.expense))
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
            .frame(height: 170)
        }
        .padding(18)
        .glassCard()
    }

    private func opacity(_ bucket: ActivityBucket) -> Double {
        guard let highlight = data.highlightKey else { return 1 }
        return bucket.key == highlight ? 1 : 0.55
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

struct RecentCard: View {
    let snapshot: HomeSnapshot
    let hidden: Bool

    private static let months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Últimos movimientos")
                .font(.subheadline.weight(.semibold))
                .padding(.bottom, 8)
            if snapshot.recent.isEmpty {
                Text("No hay movimientos en este periodo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(snapshot.recent) { tx in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(for: tx)).font(.subheadline).lineLimit(1)
                        Text(dateLabel(tx.day)).font(.caption).foregroundStyle(.secondary)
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
        let value = Money.format(tx.amount, currency: tx.currency, hidden: hidden)
        if hidden { return value }
        switch tx.type {
        case "expense": return "−" + value
        case "income": return "+" + value
        default: return value
        }
    }

    private func color(_ tx: FinanceTransaction) -> Color {
        switch tx.type {
        case "expense": return FinanceStyle.expense
        case "income": return FinanceStyle.income
        default: return .secondary
        }
    }

    private func dateLabel(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return "\(day.day) \(Self.months[day.month - 1])"
    }
}
#endif
