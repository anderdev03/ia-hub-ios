#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import Charts
import FinanceKit

@MainActor
final class ReportModel: ObservableObject {
    @Published var monthKey: String
    @Published private(set) var report: MonthlyReport?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    let currentKey: String

    init() {
        let key = MonthKey.current(today: Day.today())
        currentKey = key
        monthKey = key
    }

    func load(client: FinanceClient) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await client.monthlyReport(month: monthKey)
            if Task.isCancelled { return }
            report = result
            errorMessage = nil
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudo cargar el reporte"
        }
    }
}

struct ReportView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model = ReportModel()
    @AppStorage("finance.hidden") private var hidden = false

    var body: some View {
        SheetContainer(title: "Reporte mensual", headless: true) {
            VStack(alignment: .leading, spacing: 18) {
                MonthBar(
                    title: MonthKey.label(model.monthKey),
                    canGoForward: model.monthKey != model.currentKey,
                    onBack: { model.monthKey = MonthKey.shift(model.monthKey, by: -1) },
                    onForward: { model.monthKey = MonthKey.shift(model.monthKey, by: 1) }
                )
                ErrorLine(message: model.errorMessage)
                if let report = model.report {
                    totals(report)
                    paceCard(report)
                    if !report.risers.isEmpty { risersCard(report) }
                    categoriesCard(report)
                } else if model.isLoading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
        }
        .task(id: model.monthKey) { await model.load(client: store.client) }
    }

    private func delta(current: Double, previous: Double, inverse: Bool = false) -> some View {
        Group {
            if let pct = MonthKey.deltaPercent(current: current, previous: previous), pct != 0 {
                Text("\(pct > 0 ? "+" : "")\(pct)%")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle((inverse ? pct > 0 : pct < 0) ? FinanceStyle.expense : Palette.textSecondary)
            }
        }
    }

    private func totals(_ report: MonthlyReport) -> some View {
        HStack(alignment: .top, spacing: 10) {
            totalCell("Ingresos", report.income, color: .primary) {
                delta(current: report.income, previous: report.prev.income)
            }
            totalCell("Gastos", report.expense, color: .primary) {
                delta(current: report.expense, previous: report.prev.expense, inverse: true)
            }
            totalCell("Neto", report.net, color: report.net < 0 ? FinanceStyle.expense : .primary) {
                delta(current: report.net, previous: report.prev.net)
            }
        }
    }

    private func totalCell<Extra: View>(_ title: String, _ value: Double, color: Color, @ViewBuilder extra: () -> Extra) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Palette.textSecondary)
            Text(Money.format(value, hidden: hidden))
                .hubFont(\.callout, weight: .bold)
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            extra()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: Tokens.Radius.glass)
    }

    private func paceCard(_ report: MonthlyReport) -> some View {
        let pace = report.pace
        let sign = pace.diff > 0 ? "+" : "−"
        let paceAmount = hidden ? "••••" : sign + Money.format(Double(abs(pace.diff)))
        let axis: Visibility = hidden ? .hidden : .automatic
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                CaptionLabel(text: "Gasto acumulado")
                Spacer()
                legend(FinanceStyle.liquid, MonthKey.monthName(report.month))
                legend(Palette.textSecondary, MonthKey.monthName(report.prevMonth))
            }
            if pace.prevAtDay > 0 && pace.diff != 0 {
                Text("\(paceAmount) vs mes anterior al día \(pace.day)")
                    .font(.caption)
                    .foregroundStyle(pace.diff > 0 ? FinanceStyle.expense : Palette.textSecondary)
            }
            Chart {
                ForEach(report.days) { day in
                    if let prev = day.prev {
                        LineMark(x: .value("Día", day.day), y: .value("Importe", prev), series: .value("Serie", "prev"))
                            .foregroundStyle(Palette.textTertiary.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                    if let cur = day.cur {
                        AreaMark(x: .value("Día", day.day), y: .value("Importe", cur))
                            .foregroundStyle(FinanceStyle.liquid.opacity(0.18))
                        LineMark(x: .value("Día", day.day), y: .value("Importe", cur), series: .value("Serie", "cur"))
                            .foregroundStyle(FinanceStyle.liquid)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                }
            }
            .subtleChartGrid(showY: axis != Visibility.hidden)
            .frame(height: 170)
        }
        .padding(18)
        .glassCard()
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.caption2).foregroundStyle(Palette.textSecondary)
        }
    }

    private func risersCard(_ report: MonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CaptionLabel(text: "Han subido más")
            ForEach(report.risers) { category in
                HStack {
                    Text(category.name).font(.subheadline).lineLimit(1)
                    Spacer()
                    Text("+" + Money.format(category.delta, hidden: hidden))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(FinanceStyle.expense)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func categoriesCard(_ report: MonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: "Gasto por categoría")
            if report.spent.isEmpty {
                Text("Sin gastos este mes.").font(.subheadline).foregroundStyle(Palette.textSecondary)
            }
            ForEach(report.spent) { category in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(category.name).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(Money.format(category.amount, hidden: hidden)).font(.subheadline).monospacedDigit()
                        if category.prevAmount > 0 && category.delta != 0 {
                            let pct = abs(MonthKey.deltaPercent(current: category.amount, previous: category.prevAmount) ?? 0)
                            Text("\(category.delta > 0 ? "▲" : "▼") \(pct)%")
                                .font(.caption2)
                                .foregroundStyle(category.delta > 0 ? FinanceStyle.expense : Palette.textSecondary)
                        }
                    }
                    ProgressBar(value: category.amount / report.maxAmount, tint: FinanceStyle.expense)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}
#endif
