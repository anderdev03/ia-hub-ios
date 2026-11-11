#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

struct RecurringGroupedList: View {
    let items: [RecurringItem]
    let mode: RecurringGroupMode
    let today: Day
    let payingId: String?
    let onOpen: (RecurringItem) -> Void
    let onPay: (RecurringItem) -> Void

    @Environment(\.financeWide) private var wide

    private var groups: [RecurringOuterGroup] { RecurringGrouping.twoLevel(items, mode: mode) }

    private func spans(_ group: RecurringOuterGroup) -> Bool {
        groups.count == 1 || (mode == .cadence && group.id == "monthly" && group.groups.count > 1)
    }

    var body: some View {
        if wide {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(groups.filter(spans)) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        header(group.title)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                            ForEach(group.groups) { inner in innerView(inner) }
                        }
                    }
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    ForEach(groups.filter { !spans($0) }) { group in outerView(group) }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(groups) { group in outerView(group) }
            }
        }
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 28, alignment: .top), GridItem(.flexible(), spacing: 28, alignment: .top)]
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Palette.textSecondary)
    }

    private func outerView(_ group: RecurringOuterGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            header(group.title)
            ForEach(group.groups) { inner in innerView(inner) }
        }
    }

    private func innerView(_ inner: RecurringSubgroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(inner.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
                .padding(.top, 4)
            RecurringRowList(items: inner.items, today: today, payingId: payingId, onOpen: onOpen, onPay: onPay)
        }
    }
}

private struct CalendarLoadKey: Hashable {
    let year: Int
    let month: Int
    let revision: Int
}

private struct DayKey: Identifiable {
    let id: String
}

struct RecurringCalendarView: View {
    @ObservedObject var store: FinanceStore
    let onSelect: (RecurringItem) -> Void

    @Environment(\.financeWide) private var wide
    @AppStorage("finance.hidden") private var hidden = false
    @State private var year: Int
    @State private var month: Int
    @State private var items: [RecurringItem] = []
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var detail: DayKey?

    private let today = Day.today()
    private let weekdays = ["L", "M", "X", "J", "V", "S", "D"]

    init(store: FinanceStore, onSelect: @escaping (RecurringItem) -> Void) {
        self.store = store
        self.onSelect = onSelect
        let now = Day.today()
        _year = State(initialValue: now.year)
        _month = State(initialValue: now.month)
    }

    private var byDay: [String: [RecurringItem]] { RecurringGrouping.byDueDay(items) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(FinanceStyle.expense)
            }
            HStack(spacing: 1) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            grid
                .id("\(year)-\(month)")
                .transition(.opacity)
            legend
        }
        .padding(wide ? 18 : 12)
        .glassCard()
        .task(id: CalendarLoadKey(year: year, month: month, revision: store.revision)) { await load() }
        .sheet(item: $detail) { key in detailSheet(key.id) }
    }

    private var monthTitle: String {
        "\(Day.monthNames[month - 1]) de \(year)"
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(monthTitle).font(.subheadline.weight(.semibold))
                Text("\(items.count) \(items.count == 1 ? "recurrente" : "recurrentes")")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textTertiary)
            }
            Spacer()
            HStack(spacing: 6) {
                roundButton("chevron.left", label: "Mes anterior") { shift(-1) }
                Button { goToday() } label: {
                    Text("Hoy")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(Palette.soft))
                }
                .buttonStyle(.plain)
                roundButton("chevron.right", label: "Mes siguiente") { shift(1) }
            }
        }
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var grid: some View {
        let cells = CalendarGrid.cells(year: year, month: month)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 1) {
            ForEach(cells.indices, id: \.self) { index in
                cell(cells[index])
            }
        }
        .background(Palette.glassBorder)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func cell(_ day: Day?) -> some View {
        if let day {
            let list = loading ? [] : (byDay[day.key] ?? [])
            let isToday = day == today
            if !wide {
                compactCell(day, list, isToday: isToday)
            } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("\(day.day)")
                        .font(.system(size: wide ? 11 : 10, weight: isToday ? .bold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isToday ? Palette.onAccentFill : Palette.textSecondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(isToday ? Palette.accentFill : Color.clear))
                    Spacer(minLength: 0)
                    if list.count > 2 && !wide {
                        Button { detail = DayKey(id: day.key) } label: {
                            Text("+\(list.count - 2)")
                                .font(.system(size: 9))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(list.prefix(2)) { item in chip(item) }
                if list.count > 2 && wide {
                    Button { detail = DayKey(id: day.key) } label: {
                        Text("+\(list.count - 2) más")
                            .font(.system(size: 9))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: wide ? 104 : 76, alignment: .topLeading)
            .background(Palette.bg1)
            }
        } else {
            Palette.bg1.frame(minHeight: wide ? 104 : 54)
        }
    }

    private func compactCell(_ day: Day, _ list: [RecurringItem], isToday: Bool) -> some View {
        Button {
            if !list.isEmpty { detail = DayKey(id: day.key) }
        } label: {
            VStack(spacing: 4) {
                Text("\(day.day)")
                    .font(.system(size: 12, weight: isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Palette.onAccentFill : Palette.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(isToday ? Palette.accentFill : Color.clear))
                HStack(spacing: 3) {
                    ForEach(list.prefix(3)) { item in
                        Circle().fill(color(item)).frame(width: 5, height: 5).opacity(item.isPaid ? 0.7 : 1)
                    }
                }
                .frame(height: 6)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Palette.bg1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func color(_ item: RecurringItem) -> Color {
        if item.isPaid { return FinanceStyle.income }
        return item.isIncome ? Palette.accent : FinanceStyle.expense
    }

    private func chip(_ item: RecurringItem) -> some View {
        let tint = color(item)
        return Button { onSelect(item) } label: {
            Text(item.title)
                .strikethrough(item.isPaid)
                .font(.system(size: wide ? 10 : 9))
                .lineLimit(1)
                .foregroundStyle(tint)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(tint.opacity(0.13)))
                .opacity(item.isPaid ? 0.7 : 1)
        }
        .buttonStyle(.plain)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(FinanceStyle.expense, "Gasto")
            legendItem(Palette.accent, "Ingreso")
            legendItem(FinanceStyle.income, "Pagado")
        }
    }

    private func legendItem(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).font(.system(size: 10)).foregroundStyle(Palette.textTertiary)
        }
    }

    private func shift(_ delta: Int) {
        let base = Day(year: year, month: month, day: 1).addingMonths(delta)
        withAnimation(.easeInOut(duration: 0.28)) {
            year = base.year
            month = base.month
        }
    }

    private func goToday() {
        withAnimation(.easeInOut(duration: 0.28)) {
            year = today.year
            month = today.month
        }
    }

    private func load() async {
        loading = true
        errorMessage = nil
        do {
            let key = String(format: "%04d-%02d", year, month)
            let result = try await store.client.recurring(month: key)
            if Task.isCancelled { return }
            items = result.items
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudieron cargar los recurrentes."
        }
        loading = false
    }

    private func detailSheet(_ key: String) -> some View {
        let list = byDay[key] ?? []
        return ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 2) {
                    Text(Self.longDate(key)).font(.system(size: 17, weight: .bold))
                    Text("\(list.count) \(list.count == 1 ? "recurrente" : "recurrentes")")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                }
                VStack(spacing: 6) {
                    ForEach(list) { item in
                        Button {
                            detail = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onSelect(item) }
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(color(item)).frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Text([item.categoryName, item.accountName].compactMap { $0 }.joined(separator: " · "))
                                        .font(.system(size: 11))
                                        .foregroundStyle(Palette.textTertiary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(Money.format(item.shownAmount, hidden: hidden))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                    Text(item.isPaid ? "Pagado" : "Pendiente")
                                        .font(.system(size: 10))
                                        .foregroundStyle(item.isPaid ? FinanceStyle.income : Palette.textTertiary)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.soft))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 26)
            .padding(.bottom, 24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
    }

    private static let longFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE, d 'de' MMMM"
        return f
    }()

    private static func longDate(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return longFormatter.string(from: day.date()).capitalized
    }
}
#endif
