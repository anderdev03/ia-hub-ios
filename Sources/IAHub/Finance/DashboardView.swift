#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit

struct DashboardSection: View {
    let snapshot: HomeSnapshot
    let hidden: Bool

    @Environment(\.financeWide) private var wide

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if wide {
                HStack(alignment: .top, spacing: 16) {
                    netWorthCard.frame(maxWidth: .infinity)
                    categoryCard.frame(maxWidth: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                netWorthCard
                categoryCard
            }
            RecentCard(snapshot: snapshot, hidden: hidden)
        }
    }

    private var points: [NetWorthPoint] {
        let today = snapshot.today
        let bounds = snapshot.range.bounds(today: today)
        let end = min(bounds.to ?? today, today)
        let total = snapshot.accounts.filter { !$0.isArchived }.reduce(0) { $0 + $1.balance }
        return Dashboard.netWorth(transactions: snapshot.transactions, total: total, from: bounds.from, to: end)
    }

    private var netWorthCard: some View {
        let series = points
        let values = series.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.1, 1)
        return VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: "Evolución del patrimonio neto")
            if series.count > 1 {
                Chart(series) { point in
                    AreaMark(x: .value("Fecha", point.day.date()), y: .value("Patrimonio", point.value))
                        .foregroundStyle(FinanceStyle.income.opacity(0.18))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Fecha", point.day.date()), y: .value("Patrimonio", point.value))
                        .foregroundStyle(FinanceStyle.income)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: (low - pad)...(high + pad))
                .subtleChartGrid(showY: !hidden)
                .frame(height: 200)
            } else {
                Text("Sin datos en este periodo")
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: wide ? CGFloat.infinity : nil, alignment: .topLeading)
        .glassCard()
    }

    private var categoryCard: some View {
        let rows = Dashboard.categoryTotals(
            transactions: snapshot.transactions,
            name: { snapshot.categoryName(for: $0) }
        )
        let top = rows.first?.amount ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: "Gasto por categoría")
            if rows.isEmpty {
                Text("Sin gastos en este periodo")
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
            }
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(row.name).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(Money.format(row.amount, hidden: hidden))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.textSecondary)
                    }
                    ProgressBar(value: top > 0 ? row.amount / top : 0, tint: FinanceStyle.expense.opacity(0.8))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: wide ? CGFloat.infinity : nil, alignment: .topLeading)
        .glassCard()
    }
}
#endif
