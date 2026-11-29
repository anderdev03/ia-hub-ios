#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class TransactionsModel: ObservableObject {
    @Published var filters = HistoryFilters()
    @Published private(set) var sections: [DaySection] = []
    @Published private(set) var totals: Totals = .zero
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    let today = Day.today()

    func load(client: FinanceClient) async {
        if !filters.search.isEmpty {
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
        }
        isLoading = true
        defer { isLoading = false }
        let filter = filters.apiFilter(today: today)
        if sections.isEmpty {
            let replay = FinanceClient(transport: ReplayTransport(store: DiskResponseStore.shared))
            if let cached = try? await replay.transactionPage(filter: filter, page: 1), sections.isEmpty {
                sections = TransactionList.sections(cached.items)
                totals = cached.totals
            }
        }
        do {
            let first = try await client.transactionPage(filter: filter, page: 1)
            var items = first.items
            if first.totalPages > 1 {
                for page in 2...min(first.totalPages, 6) {
                    items.append(contentsOf: try await client.transactionPage(filter: filter, page: page).items)
                }
            }
            if Task.isCancelled { return }
            sections = TransactionList.sections(items)
            totals = first.totals
            errorMessage = nil
        } catch let error as FinanceError {
            if Task.isCancelled { return }
            errorMessage = error.errorDescription
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudieron cargar los movimientos."
        }
    }
}

private struct TransactionsKey: Equatable {
    let filters: HistoryFilters
    let revision: Int
}

struct TransactionsView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model = TransactionsModel()
    @AppStorage("finance.hidden") private var hidden = false
    let onClose: () -> Void

    @Environment(\.financeWide) private var wide
    @State private var showNew = false
    @State private var showFilters = false
    @State private var editing: FinanceTransaction?

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Histórico", onClose: onClose, onAdd: { showNew = true })
                    controls
                    activeChips
                    summary
                    ErrorLine(message: model.errorMessage)
                    if model.sections.isEmpty && !model.isLoading {
                        Text("No hay movimientos con estos filtros.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                    if wide {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 18, alignment: .top), GridItem(.flexible(), alignment: .top)],
                            alignment: .leading,
                            spacing: 18
                        ) {
                            ForEach(model.sections) { section in
                                daySection(section)
                            }
                        }
                    } else {
                        ForEach(model.sections) { section in
                            daySection(section)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .pageColumn(web: FinanceLayout.webColumn)
            }
            .refreshable { await model.load(client: store.client) }
        }
        .onAppear { consumeRequest() }
        .onChange(of: store.historyRequest) { _ in consumeRequest() }
        .task(id: TransactionsKey(filters: model.filters, revision: store.revision)) {
            await model.load(client: store.client)
        }
        .sheet(isPresented: $showNew) { TransactionFormView(store: store) }
        .sheet(item: $editing) { tx in TransactionFormView(store: store, editing: tx) }
        .sheet(isPresented: $showFilters) {
            HistoryFiltersSheet(
                store: store,
                filters: $model.filters,
                today: model.today,
                count: model.sections.reduce(0) { $0 + $1.items.count }
            )
        }
    }

    private func consumeRequest() {
        guard let request = store.historyRequest else { return }
        model.filters = request
        store.historyRequest = nil
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            ExpandableSearch(text: $model.filters.search)
            Button { showFilters = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Palette.soft))
                    .overlay(alignment: .topTrailing) {
                        if filterCount > 0 {
                            Text("\(filterCount)")
                                .font(.system(size: 10, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Palette.onAccentFill)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Capsule().fill(Palette.accentFill))
                                .offset(x: 4, y: -4)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filtros")
        }
    }

    private struct ActiveChip: Identifiable {
        let id: String
        let label: String
        let clear: () -> Void
    }

    private var chips: [ActiveChip] {
        let f = model.filters
        var result: [ActiveChip] = []
        if f.range != .month {
            result.append(ActiveChip(id: "range", label: f.range == .custom ? customLabel : f.range.label) { model.filters.range = .month })
        }
        if !f.type.isEmpty {
            result.append(ActiveChip(id: "type", label: HistoryFilters.typeOptions.first { $0.id == f.type }?.label ?? f.type) { model.filters.type = ""; model.filters.categoryId = "" })
        }
        if !f.accountId.isEmpty {
            result.append(ActiveChip(id: "account", label: store.accountName(f.accountId)) { model.filters.accountId = "" })
        }
        if !f.categoryId.isEmpty {
            result.append(ActiveChip(id: "category", label: store.categoryName(f.categoryId) ?? "Categoría") { model.filters.categoryId = "" })
        }
        if !f.amountMin.isEmpty || !f.amountMax.isEmpty {
            let label = !f.amountMin.isEmpty && !f.amountMax.isEmpty
                ? "\(f.amountMin) – \(f.amountMax) €"
                : (!f.amountMin.isEmpty ? "Desde \(f.amountMin) €" : "Hasta \(f.amountMax) €")
            result.append(ActiveChip(id: "amount", label: label) { model.filters.amountMin = ""; model.filters.amountMax = "" })
        }
        if f.sort != .newest {
            result.append(ActiveChip(id: "sort", label: f.sort.label) { model.filters.sort = .newest })
        }
        if !f.search.isEmpty {
            result.append(ActiveChip(id: "search", label: "“\(f.search)”") { model.filters.search = "" })
        }
        return result
    }

    private var filterCount: Int { chips.filter { $0.id != "search" }.count }

    @ViewBuilder
    private var activeChips: some View {
        let list = chips
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(list) { chip in
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) { chip.clear() }
                        } label: {
                            HStack(spacing: 6) {
                                Text(chip.label).font(.system(size: 12, weight: .semibold))
                                Image(systemName: "xmark").font(.system(size: 9, weight: .light))
                            }
                            .foregroundStyle(Palette.accent)
                            .padding(.leading, 12)
                            .padding(.trailing, 9)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Palette.accent.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
            }
        }
    }

    private var customLabel: String {
        guard model.filters.range == .custom else { return "Fechas" }
        let from = model.filters.customFrom.map { "\($0.day) \(Day.shortMonthNames[$0.month - 1])" } ?? "…"
        let to = model.filters.customTo.map { "\($0.day) \(Day.shortMonthNames[$0.month - 1])" } ?? "…"
        return "\(from) → \(to)"
    }

    private var summary: some View {
        HStack(spacing: 10) {
            cell("Ingresos", model.totals.income, FinanceStyle.income)
            cell("Gastos", model.totals.expense, FinanceStyle.expense)
            cell("Balance", model.totals.net, model.totals.net >= 0 ? FinanceStyle.income : FinanceStyle.expense)
        }
    }

    private func cell(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(Palette.textSecondary)
            Text(Money.format(value, hidden: hidden))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 18)
    }

    private func daySection(_ section: DaySection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(TransactionList.dayTitle(section.day, today: model.today))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(Money.format(section.net, hidden: hidden))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
            }
            .padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(section.items.enumerated()), id: \.element.id) { index, tx in
                    Button { editing = tx } label: { row(tx) }
                        .buttonStyle(.plain)
                    if index < section.items.count - 1 { Hairline().padding(.leading, 56) }
                }
            }
            .padding(.horizontal, 14)
            .glassCard(radius: 22)
        }
    }

    private func row(_ tx: FinanceTransaction) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon(tx))
                .font(.system(size: 14, weight: .light))
                .frame(width: 32, height: 32)
                .foregroundStyle(color(tx))
                .background(Circle().fill(color(tx).opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title(tx)).font(.subheadline).lineLimit(1)
                Text(subtitle(tx)).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
            }
            Spacer()
            Text(amount(tx))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color(tx))
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func title(_ tx: FinanceTransaction) -> String {
        if let note = tx.note, !note.isEmpty { return note }
        if let name = store.categoryName(tx.categoryId) { return name }
        switch tx.type {
        case "transfer": return "Transferencia"
        case "adjustment": return "Ajuste de saldo"
        default: return "Movimiento"
        }
    }

    private func subtitle(_ tx: FinanceTransaction) -> String {
        var parts = [store.accountName(tx.accountId)]
        if tx.type == "transfer", let to = tx.transferToAccountId { parts.append("→ " + store.accountName(to)) }
        if let name = store.categoryName(tx.categoryId), tx.note?.isEmpty == false { parts.append(name) }
        return parts.joined(separator: " · ")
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

    private func icon(_ tx: FinanceTransaction) -> String {
        switch tx.type {
        case "income": return "arrow.down.left"
        case "expense": return "arrow.up.right"
        case "adjustment": return "plusminus"
        default: return "arrow.left.arrow.right"
        }
    }

    private func color(_ tx: FinanceTransaction) -> Color {
        switch tx.type {
        case "income": return FinanceStyle.income
        case "expense": return FinanceStyle.expense
        case "adjustment": return tx.amount < 0 ? FinanceStyle.expense : FinanceStyle.income
        default: return FinanceStyle.liquid
        }
    }
}

struct ExpandableSearch: View {
    @Binding var text: String

    @State private var open = false
    @FocusState private var focused: Bool

    private var expanded: Bool { open || !text.isEmpty }

    var body: some View {
        HStack(spacing: 8) {
            if expanded {
                TextField(
                    "Buscar",
                    text: $text,
                    prompt: Text("Buscar").foregroundColor(Palette.textTertiary.opacity(0.7))
                )
                .font(.system(size: 16))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .underlined(active: focused)
                .transition(.opacity)
                if !text.isEmpty {
                    Button {
                        text = ""
                        focused = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .light))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Borrar búsqueda")
                }
            }
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { open = true }
                focused = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Palette.soft))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Buscar")
        }
        .frame(width: expanded ? 240 : 40, alignment: .trailing)
        .clipped()
        .onChange(of: focused) { isFocused in
            if !isFocused && text.isEmpty {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { open = false }
            }
        }
    }
}

private enum FilterPicker: Int, Identifiable {
    case account
    case category
    case sort
    case from
    case to

    var id: Int { rawValue }
}

struct HistoryFiltersSheet: View {
    @ObservedObject var store: FinanceStore
    @Binding var filters: HistoryFilters
    let today: Day
    let count: Int

    @State private var picker: FilterPicker?
    @State private var contentHeight: CGFloat = 560

    private var fromBinding: Binding<Day> {
        Binding(get: { filters.customFrom ?? today.firstOfMonth() }, set: { filters.customFrom = $0 })
    }

    private var toBinding: Binding<Day> {
        Binding(get: { filters.customTo ?? today }, set: { filters.customTo = $0 })
    }

    private var accountLabel: String? {
        filters.accountId.isEmpty ? nil : store.accountName(filters.accountId)
    }

    private var categoryLabel: String? {
        filters.categoryId.isEmpty ? nil : store.categoryName(filters.categoryId)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 0) {
                    ForEach(HistoryRange.allCases) { range in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                if range == .custom, filters.range != .custom {
                                    filters.customFrom = today.firstOfMonth()
                                    filters.customTo = today
                                }
                                filters.range = range
                            }
                        } label: {
                            DotTab(title: range.label, selected: filters.range == range)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if filters.range == .custom {
                    HStack(spacing: 0) {
                        FieldRow(symbol: "calendar") {
                            PickerButton(placeholder: "Desde", value: DayLabel.text(fromBinding.wrappedValue)) { picker = .from }
                        }
                        .frame(maxWidth: .infinity)
                        FieldRow(symbol: "calendar") {
                            PickerButton(placeholder: "Hasta", value: DayLabel.text(toBinding.wrappedValue)) { picker = .to }
                        }
                        .padding(.leading, 12)
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 12)
                    .transition(.opacity)
                }

                HStack(spacing: 0) {
                    ForEach(HistoryFilters.typeOptions) { option in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                filters.type = option.id
                                filters.categoryId = ""
                            }
                        } label: {
                            DotTab(title: option.label, selected: filters.type == option.id)
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(spacing: 0) {
                    Hairline()
                    twoColumns(
                        left: FieldRow(symbol: "wallet.pass") {
                            PickerButton(placeholder: "Cuenta", value: accountLabel) { picker = .account }
                        },
                        right: FieldRow(symbol: "tag") {
                            PickerButton(placeholder: "Categoría", value: categoryLabel) { picker = .category }
                        }
                    )
                    Hairline()
                    twoColumns(
                        left: FieldRow(symbol: "eurosign") {
                            TextField("Mín", text: $filters.amountMin, prompt: Text("Mín").foregroundColor(Palette.textTertiary.opacity(0.7)))
                                .keyboardType(.decimalPad)
                                .font(.system(size: 14))
                                .padding(.vertical, 13)
                            Text("–").foregroundStyle(Palette.textTertiary)
                            TextField("Máx", text: $filters.amountMax, prompt: Text("Máx").foregroundColor(Palette.textTertiary.opacity(0.7)))
                                .keyboardType(.decimalPad)
                                .font(.system(size: 14))
                                .padding(.vertical, 13)
                        },
                        right: FieldRow(symbol: "arrow.up.arrow.down") {
                            PickerButton(placeholder: "Orden", value: filters.sort.label) { picker = .sort }
                        }
                    )
                }
                .padding(.horizontal, 12)

                HStack(spacing: 14) {
                    RoundButton(symbol: "eraser", label: "Limpiar filtros", danger: true, disabled: filters.activeFilterCount == 0 && filters.range == .month) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            filters.clearFilters()
                            filters.range = .month
                        }
                    }
                    Text("\(count) movimiento\(count == 1 ? "" : "s")")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Palette.textTertiary)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 14)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { contentHeight = proxy.size.height }
                        .onChange(of: proxy.size.height) { value in contentHeight = value }
                }
            )
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(contentHeight + 8)])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .sheet(item: $picker) { item in pickerSheet(item) }
    }

    private func twoColumns<L: View, R: View>(left: L, right: R) -> some View {
        HStack(spacing: 0) {
            left.frame(maxWidth: .infinity)
            Rectangle().fill(Palette.glassBorder).frame(width: 1)
            right.padding(.leading, 12).frame(maxWidth: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func withAll(_ sections: [GridPickerSection], label: String) -> [GridPickerSection] {
        [GridPickerSection(id: "__all", title: nil, items: [GridPickerItem(id: "", label: label, icon: .symbol("nosign"))])] + sections
    }

    private var categorySections: [GridPickerSection] {
        let kinds: [TransactionKind] = filters.type.isEmpty
            ? [.expense, .income, .transfer]
            : (TransactionKind(rawValue: filters.type).map { $0 == .adjustment ? [] : [$0] } ?? [])
        var result: [GridPickerSection] = []
        for kind in kinds {
            for section in PickerSections.categories(store.categoryTree, kind: kind, required: true) {
                result.append(GridPickerSection(id: kind.rawValue + "|" + section.id, title: section.title, items: section.items))
            }
        }
        return withAll(result, label: "Todas las categorías")
    }

    @ViewBuilder
    private func pickerSheet(_ item: FilterPicker) -> some View {
        switch item {
        case .account:
            GridPickerSheet(
                sections: withAll(PickerSections.accounts(store.activeAccounts), label: "Todas las cuentas"),
                selected: filters.accountId
            ) { filters.accountId = $0 }
        case .category:
            GridPickerSheet(sections: categorySections, selected: filters.categoryId, compact: true) { filters.categoryId = $0 }
        case .sort:
            GridPickerSheet(
                sections: [
                    GridPickerSection(
                        id: "sort",
                        title: nil,
                        items: HistorySort.allCases.map { GridPickerItem(id: $0.rawValue, label: $0.label, icon: .symbol(sortSymbol($0))) }
                    ),
                ],
                selected: filters.sort.rawValue
            ) { filters.sort = HistorySort(rawValue: $0) ?? .newest }
        case .from:
            DateSheet(day: fromBinding)
        case .to:
            DateSheet(day: toBinding)
        }
    }

    private func sortSymbol(_ sort: HistorySort) -> String {
        switch sort {
        case .newest: return "clock"
        case .oldest: return "clock.arrow.circlepath"
        case .highest: return "arrow.up.right"
        case .lowest: return "arrow.down.right"
        }
    }
}
#endif
