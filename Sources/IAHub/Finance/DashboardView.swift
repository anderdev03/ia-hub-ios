#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit

extension Palette {
    static let chart: [Color] = [
        Color(light: 0x76674C, dark: 0xCFC3AB),
        Color(light: 0xA0544F, dark: 0xC58882),
        Color(light: 0x4F7355, dark: 0x87AF87),
        Color(light: 0xA89984, dark: 0xA89984),
        Color(light: 0x504945, dark: 0xEBDBB2),
        Color(light: 0x7C6F64, dark: 0x928374),
        Color(light: 0x8F4F63, dark: 0xD3869B),
        Color(light: 0xBDAE93, dark: 0xBDAE93),
    ]
}

struct DashboardSection: View {
    let snapshot: HomeSnapshot
    let hidden: Bool

    @Environment(\.financeWide) private var wide
    @State private var hiddenAccounts: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if wide {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        netWorthCard
                        accountsCard
                        cumulativeCard
                        categoryDonutCard
                        monthlyCard
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 16) {
                        patrimonyCard
                        topMovesCard
                        topCategoriesCard
                    }
                    .frame(width: 300)
                }
            } else {
                netWorthCard
                accountsCard
                cumulativeCard
                categoryDonutCard
                monthlyCard
                patrimonyCard
                topMovesCard
                topCategoriesCard
            }
            RecentCard(snapshot: snapshot, hidden: hidden)
        }
    }

    private var bounds: (from: Day?, to: Day) {
        let today = snapshot.today
        let range = snapshot.range.bounds(today: today)
        return (range.from, min(range.to ?? today, today))
    }

    private var activeAccounts: [Account] { snapshot.accounts.filter { !$0.isArchived } }

    private var netWorth: [NetWorthPoint] {
        let total = activeAccounts.reduce(0) { $0 + $1.balance }
        return Dashboard.netWorth(transactions: snapshot.transactions, total: total, from: bounds.from, to: bounds.to)
    }

    private func card<Content: View>(_ title: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.subheadline.weight(.medium)) }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassCard()
    }

    private var netWorthCard: some View {
        let series = netWorth
        let values = series.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.1, 1)
        return card("Evolución del patrimonio neto") {
            if series.count > 1 {
                Chart(series) { point in
                    AreaMark(
                        x: .value("Fecha", point.day.date()),
                        yStart: .value("Base", low - pad),
                        yEnd: .value("Patrimonio", point.value)
                    )
                    .foregroundStyle(FinanceStyle.income.opacity(0.18))
                    .interpolationMethod(.monotone)
                    LineMark(x: .value("Fecha", point.day.date()), y: .value("Patrimonio", point.value))
                        .foregroundStyle(FinanceStyle.income)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: (low - pad)...(high + pad))
                .subtleChartGrid(showY: !hidden)
                .transaction { $0.animation = nil }
                .frame(height: 220)
            } else {
                emptyText
            }
        }
    }

    private var accountsCard: some View {
        let accounts = activeAccounts
        let grouped = Dictionary(
            grouping: Dashboard.accountSeries(
                transactions: snapshot.transactions,
                accounts: accounts,
                from: bounds.from,
                to: bounds.to
            ),
            by: \.accountId
        )
        return card(accounts.count > 1 ? "Saldo por cuenta" : nil) {
            if accounts.count > 1 {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6, alignment: .leading)], spacing: 6) {
                    ForEach(accounts.indices, id: \.self) { index in
                        chip(accounts[index], color: Palette.chart[index % Palette.chart.count])
                    }
                }
                Chart {
                    ForEach(accounts.indices, id: \.self) { index in
                        let account = accounts[index]
                        if !hiddenAccounts.contains(account.id) {
                            ForEach(grouped[account.id] ?? []) { point in
                                LineMark(
                                    x: .value("Fecha", point.day.date()),
                                    y: .value("Saldo", point.value),
                                    series: .value("Cuenta", account.id)
                                )
                                .foregroundStyle(Palette.chart[index % Palette.chart.count])
                                .interpolationMethod(.monotone)
                            }
                        }
                    }
                }
                .subtleChartGrid(showY: !hidden)
                .frame(height: 220)
            }
        }
    }

    private func chip(_ account: Account, color: Color) -> some View {
        let on = !hiddenAccounts.contains(account.id)
        return Button {
            toggle(account.id)
        } label: {
            HStack(spacing: 6) {
                Circle().fill(on ? color : Palette.textTertiary.opacity(0.4)).frame(width: 7, height: 7)
                Text(account.name)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(on ? color : Palette.textTertiary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(on ? color.opacity(0.10) : Color.clear))
            .overlay(Capsule().strokeBorder(on ? color.opacity(0.42) : Palette.glassBorder, lineWidth: 1))
            .opacity(on ? 1 : 0.6)
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ id: String) {
        var next = hiddenAccounts
        if next.contains(id) {
            next.remove(id)
        } else {
            next.insert(id)
            if activeAccounts.allSatisfy({ next.contains($0.id) }) { return }
        }
        hiddenAccounts = next
    }

    private var cumulativeCard: some View {
        let series = Dashboard.cumulative(transactions: snapshot.transactions, from: bounds.from, to: bounds.to)
        return card("Gastos e ingresos acumulados") {
            if series.count > 1 {
                Chart {
                    ForEach(series) { point in
                        LineMark(x: .value("Fecha", point.day.date()), y: .value("Importe", point.income), series: .value("Tipo", "Ingresos"))
                            .foregroundStyle(FinanceStyle.income)
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Fecha", point.day.date()), y: .value("Importe", point.expense), series: .value("Tipo", "Gastos"))
                            .foregroundStyle(FinanceStyle.expense)
                            .interpolationMethod(.monotone)
                    }
                }
                .subtleChartGrid(showY: !hidden)
                .frame(height: 220)
            } else {
                emptyText
            }
        }
    }

    private var categoryDonutCard: some View {
        let rows = Dashboard.categoryTotals(
            transactions: snapshot.transactions,
            name: { snapshot.categoryName(for: $0) },
            limit: 8
        )
        return card("Gastos por categoría") {
            if rows.isEmpty {
                emptyText
            } else {
                RingChart(slices: rows.indices.map { (value: rows[$0].amount, color: Palette.chart[$0 % Palette.chart.count]) })
                    .frame(width: 240, height: 240)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows.indices, id: \.self) { index in
                        HStack(spacing: 10) {
                            Circle().fill(Palette.chart[index % Palette.chart.count]).frame(width: 8, height: 8)
                            Text(rows[index].name).font(.system(size: 13)).foregroundStyle(Palette.textSecondary).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(Money.format(rows[index].amount, hidden: hidden))
                                .font(.system(size: 13))
                                .monospacedDigit()
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private var monthlyCard: some View {
        let months = Dashboard.monthly(transactions: snapshot.transactions)
        return card("Ingresos vs Gastos mensual") {
            if months.isEmpty {
                emptyText
            } else {
                Chart {
                    ForEach(months) { month in
                        BarMark(x: .value("Mes", Self.monthLabel(month.key)), y: .value("Importe", month.income), width: .fixed(20))
                            .cornerRadius(10)
                            .foregroundStyle(FinanceStyle.income.opacity(0.9))
                            .position(by: .value("Tipo", "Ingresos"))
                        BarMark(x: .value("Mes", Self.monthLabel(month.key)), y: .value("Importe", month.expense), width: .fixed(20))
                            .cornerRadius(10)
                            .foregroundStyle(FinanceStyle.expense.opacity(0.9))
                            .position(by: .value("Tipo", "Gastos"))
                    }
                }
                .subtleChartGrid(showY: !hidden)
                .frame(height: 220)
            }
        }
    }

    private static func monthLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let m = Int(parts[1]), (1...12).contains(m) else { return key }
        return Day.shortMonthNames[m - 1]
    }

    private var patrimonyCard: some View {
        let series = netWorth
        let values = series.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.1, 1)
        return card(nil) {
            HStack {
                Text("Patrimonio").font(.system(size: 12)).foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(snapshot.range.summaryLabel).font(.system(size: 11)).foregroundStyle(Palette.textTertiary)
            }
            Text(Money.format(activeAccounts.reduce(0) { $0 + $1.balance }, hidden: hidden))
                .font(.system(size: 22, weight: .bold))
                .monospacedDigit()
            if series.count > 1 {
                Chart(series) { point in
                    AreaMark(
                        x: .value("Fecha", point.day.date()),
                        yStart: .value("Base", low - pad),
                        yEnd: .value("Patrimonio", point.value)
                    )
                    .foregroundStyle(FinanceStyle.income.opacity(0.15))
                    LineMark(x: .value("Fecha", point.day.date()), y: .value("Patrimonio", point.value))
                        .foregroundStyle(FinanceStyle.income)
                }
                .chartYScale(domain: (low - pad)...(high + pad))
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 64)
            }
        }
    }

    private var topMovesCard: some View {
        let moves = Dashboard.topExpenses(transactions: snapshot.transactions)
        return card("Top movimientos") {
            if moves.isEmpty { emptyText }
            ForEach(moves) { tx in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(tx)).font(.subheadline).lineLimit(1)
                        Text(dateText(tx.day)).font(.system(size: 11)).foregroundStyle(Palette.textTertiary)
                    }
                    Spacer()
                    Text(Money.format(tx.amount, hidden: hidden))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(FinanceStyle.expense)
                }
            }
        }
    }

    private var topCategoriesCard: some View {
        let rows = Dashboard.categoryTotals(
            transactions: snapshot.transactions,
            name: { snapshot.categoryName(for: $0) },
            limit: 3
        )
        let top = rows.first?.amount ?? 0
        return card("Top categorías") {
            if rows.isEmpty { emptyText }
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(row.name).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(Money.format(row.amount, hidden: hidden))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Palette.textSecondary)
                    }
                    ProgressBar(value: top > 0 ? row.amount / top : 0, tint: FinanceStyle.expense.opacity(0.8))
                }
            }
        }
    }

    private var emptyText: some View {
        Text("Sin datos en este periodo")
            .font(.footnote)
            .foregroundStyle(Palette.textSecondary)
    }

    private func title(_ tx: FinanceTransaction) -> String {
        if let note = tx.note, !note.isEmpty { return note }
        return snapshot.categoryName(for: tx.categoryId) ?? "Movimiento"
    }

    private func dateText(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return String(format: "%02d/%02d/%d", day.day, day.month, day.year)
    }
}

struct RingChart: View {
    let slices: [(value: Double, color: Color)]
    var lineWidth: CGFloat = 38
    var diameter: CGFloat = 240

    private struct Arc: Identifiable {
        let id: Int
        let start: CGFloat
        let end: CGFloat
        let color: Color
        let rounded: Bool
    }

    private var arcs: [Arc] {
        let positives = slices.filter { $0.value > 0 }
        let total = positives.reduce(0) { $0 + $1.value }
        guard total > 0 else { return [] }
        let radius = (diameter - lineWidth) / 2
        let cap = (lineWidth / 2) / (2 * .pi * radius)
        let gap: CGFloat = 0.008
        var offset: CGFloat = 0
        var result: [Arc] = []
        for (index, slice) in positives.enumerated() {
            let fraction = CGFloat(slice.value / total)
            let rounded = fraction > 2 * cap + 0.02
            let inset = rounded ? cap + gap / 2 : gap / 2
            let start = offset + inset
            let end = max(offset + fraction - inset, start + 0.001)
            result.append(Arc(id: index, start: start, end: end, color: slice.color, rounded: rounded))
            offset += fraction
        }
        return result
    }

    var body: some View {
        ZStack {
            ForEach(arcs) { arc in
                Circle()
                    .trim(from: arc.start, to: arc.end)
                    .stroke(arc.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: arc.rounded ? .round : .butt))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
        .frame(width: diameter, height: diameter)
    }
}
#endif
