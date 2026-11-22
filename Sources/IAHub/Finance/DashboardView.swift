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

struct DashboardData: Sendable {
    let netWorth: [NetWorthPoint]
    let accountSeries: [String: [AccountPoint]]
    let cumulative: [CumulativePoint]
    let categories: [CategoryTotal]
    let monthly: [MonthTotal]
    let topMoves: [FinanceTransaction]

    static func compute(_ snapshot: HomeSnapshot) -> DashboardData {
        let today = snapshot.today
        let range = snapshot.range.bounds(today: today)
        let end = min(range.to ?? today, today)
        let accounts = snapshot.accounts.filter { !$0.isArchived }
        let total = accounts.reduce(0) { $0 + $1.balance }
        return DashboardData(
            netWorth: Dashboard.netWorth(transactions: snapshot.transactions, total: total, from: range.from, to: end),
            accountSeries: Dictionary(
                grouping: Dashboard.accountSeries(transactions: snapshot.transactions, accounts: accounts, from: range.from, to: end),
                by: \.accountId
            ),
            cumulative: Dashboard.cumulative(transactions: snapshot.transactions, from: range.from, to: end),
            categories: Dashboard.categoryTotals(
                transactions: snapshot.transactions,
                name: { snapshot.categoryName(for: $0) },
                limit: 8
            ),
            monthly: Dashboard.monthly(transactions: snapshot.transactions),
            topMoves: Dashboard.topExpenses(transactions: snapshot.transactions)
        )
    }
}

struct DashboardSection: View {
    let snapshot: HomeSnapshot
    let hidden: Bool

    @State private var data: DashboardData?

    var body: some View {
        Group {
            if let data {
                DashboardContent(snapshot: snapshot, hidden: hidden, data: data)
                    .transition(.opacity)
            } else {
                VStack(spacing: 16) {
                    SkeletonCard(height: 260)
                    SkeletonCard(height: 260)
                }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: data == nil)
        .task(id: snapshot) {
            let current = snapshot
            let computed = await Task.detached(priority: .userInitiated) { DashboardData.compute(current) }.value
            data = computed
        }
    }
}

struct DashboardContent: View {
    let snapshot: HomeSnapshot
    let hidden: Bool
    let data: DashboardData

    @Environment(\.financeWide) private var wide
    @State private var hiddenAccounts: Set<String> = []
    @State private var hiddenCategories: Set<String> = []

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

    private var activeAccounts: [Account] { snapshot.accounts.filter { !$0.isArchived } }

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
        let series = data.netWorth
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
        let grouped = data.accountSeries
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
        let series = data.cumulative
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
        let rows = data.categories
        return card("Gastos por categoría") {
            if rows.isEmpty {
                emptyText
            } else {
                CategoryDonut(
                    all: rows.indices.map {
                        DonutSlice(id: rows[$0].name, value: rows[$0].amount, color: Palette.chart[$0 % Palette.chart.count])
                    },
                    hidden: hiddenCategories
                )
                .frame(width: 240, height: 240)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(rows.indices, id: \.self) { index in
                        let row = rows[index]
                        let on = !hiddenCategories.contains(row.name)
                        Button {
                            toggleCategory(row.name, all: rows.map(\.name))
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(on ? Palette.chart[index % Palette.chart.count] : Palette.textTertiary.opacity(0.35))
                                    .frame(width: 8, height: 8)
                                Text(row.name)
                                    .strikethrough(!on)
                                    .font(.system(size: 13))
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text(Money.format(row.amount, hidden: hidden))
                                    .font(.system(size: 13))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(on ? Palette.textSecondary : Palette.textTertiary)
                            .opacity(on ? 1 : 0.6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func toggleCategory(_ name: String, all: [String]) {
        var next = hiddenCategories
        if next.contains(name) {
            next.remove(name)
        } else {
            next.insert(name)
            if all.allSatisfy({ next.contains($0) }) { return }
        }
        Haptics.tap()
        withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { hiddenCategories = next }
    }

    private var monthlyCard: some View {
        let months = data.monthly
        return card("Ingresos vs Gastos mensual") {
            if months.isEmpty {
                emptyText
            } else {
                Chart {
                    ForEach(months) { month in
                        BarMark(x: .value("Mes", Self.monthLabel(month.key)), y: .value("Importe", month.income), width: .ratio(0.86))
                            .cornerRadius(7)
                            .foregroundStyle(FinanceStyle.income.opacity(0.9))
                            .position(by: .value("Tipo", "Ingresos"))
                        BarMark(x: .value("Mes", Self.monthLabel(month.key)), y: .value("Importe", month.expense), width: .ratio(0.86))
                            .cornerRadius(7)
                            .foregroundStyle(FinanceStyle.expense.opacity(0.9))
                            .position(by: .value("Tipo", "Gastos"))
                    }
                }
                .subtleChartGrid(showY: !hidden, reveal: .vertical)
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
        let series = data.netWorth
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
                .revealOnAppear()
                .frame(height: 64)
            }
        }
    }

    private var topMovesCard: some View {
        let moves = data.topMoves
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
        let rows = Array(data.categories.prefix(3))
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

struct DonutSegment: Shape {
    var start: Double
    var end: Double
    var cornerRadius: CGFloat = 9

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(start, end) }
        set {
            start = newValue.first
            end = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard end - start > 0.0004 else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.62
        let gap = 0.012
        let a0 = -Double.pi / 2 + 2 * Double.pi * start + gap / 2
        let a1 = -Double.pi / 2 + 2 * Double.pi * end - gap / 2
        guard a1 - a0 > 0.002 else { return path }

        let half = (a1 - a0) / 2 * 0.98
        let sine = sin(half)
        var c = min(Double(cornerRadius), (Double(outer - inner)) / 2 - 0.1, Double(inner) * sine / (1 - sine))
        c = max(c, 0.01)
        let R = Double(outer), r = Double(inner)
        let theta = asin(c / (R - c))
        let phi = asin(c / (r + c))

        func point(_ radius: Double, _ angle: Double) -> CGPoint {
            CGPoint(x: center.x + CGFloat(radius * cos(angle)), y: center.y + CGFloat(radius * sin(angle)))
        }
        func arc(around middle: CGPoint, radius: Double, from: Double, to: Double) -> [CGPoint] {
            let steps = max(3, Int(abs(to - from) / 0.08))
            return (0...steps).map { index in
                let angle = from + (to - from) * Double(index) / Double(steps)
                return CGPoint(x: middle.x + CGFloat(radius * cos(angle)), y: middle.y + CGFloat(radius * sin(angle)))
            }
        }
        func ring(_ radius: Double, from: Double, to: Double) -> [CGPoint] {
            let steps = max(3, Int(abs(to - from) / 0.04))
            return (0...steps).map { index in point(radius, from + (to - from) * Double(index) / Double(steps)) }
        }

        var points: [CGPoint] = []
        points += arc(around: point(R - c, a0 + theta), radius: c, from: a0 - .pi / 2, to: a0 + theta)
        points += ring(R, from: a0 + theta, to: a1 - theta)
        points += arc(around: point(R - c, a1 - theta), radius: c, from: a1 - theta, to: a1 + .pi / 2)
        points += arc(around: point(r + c, a1 - phi), radius: c, from: a1 + .pi / 2, to: a1 - phi + .pi)
        points += ring(r, from: a1 - phi, to: a0 + phi)
        points += arc(around: point(r + c, a0 + phi), radius: c, from: a0 + phi + .pi, to: a0 + 1.5 * .pi)

        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }
}

struct CategoryDonut: View {
    let all: [DonutSlice]
    let hidden: Set<String>

    @State private var appeared = false

    private struct Layout: Identifiable {
        let id: String
        let start: Double
        let end: Double
        let color: Color
    }

    private var layout: [Layout] {
        let visibleTotal = all.filter { !hidden.contains($0.id) }.reduce(0) { $0 + $1.value }
        var offset = 0.0
        return all.map { slice in
            let isHidden = hidden.contains(slice.id) || visibleTotal <= 0
            let fraction = isHidden ? 0 : slice.value / visibleTotal
            let item = Layout(id: slice.id, start: offset, end: offset + fraction, color: slice.color)
            offset += fraction
            return item
        }
    }

    var body: some View {
        ZStack {
            ForEach(layout) { item in
                DonutSegment(start: appeared ? item.start : 0, end: appeared ? item.end : 0)
                    .fill(item.color)
            }
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.82), value: hidden)
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) { appeared = true }
        }
    }
}

struct DonutSlice: Identifiable {
    let id: String
    let value: Double
    let color: Color
}

#endif
