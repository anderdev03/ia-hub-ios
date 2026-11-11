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

    @State private var showNew = false
    @State private var showFilters = false
    @State private var editing: FinanceTransaction?

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Histórico", onClose: onClose, onAdd: { showNew = true })
                    searchBar
                    rangeBar
                    summary
                    ErrorLine(message: model.errorMessage)
                    if model.sections.isEmpty && !model.isLoading {
                        Text("No hay movimientos con estos filtros.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                    ForEach(model.sections) { section in
                        daySection(section)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.load(client: store.client) }
        }
        .task(id: TransactionsKey(filters: model.filters, revision: store.revision)) {
            await model.load(client: store.client)
        }
        .sheet(isPresented: $showNew) { TransactionFormView(store: store) }
        .sheet(item: $editing) { tx in TransactionFormView(store: store, editing: tx) }
        .sheet(isPresented: $showFilters) { HistoryFiltersSheet(store: store, filters: $model.filters, today: model.today) }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.textSecondary)
            TextField("Buscar", text: $model.filters.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !model.filters.search.isEmpty {
                Button { model.filters.search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.textSecondary)
                }
                .buttonStyle(.plain)
            }
            Button { showFilters = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                    if model.filters.activeFilterCount > 0 {
                        Text("\(model.filters.activeFilterCount)").font(.caption.weight(.bold))
                    }
                }
                .foregroundStyle(model.filters.activeFilterCount > 0 ? FinanceStyle.liquid : Palette.textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filtros")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCapsule()
    }

    private var rangeBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HistoryRange.presets) { range in
                    SoftChip(title: range.label, selected: model.filters.range == range) {
                        model.filters.range = range
                    }
                }
                SoftChip(title: customLabel, systemImage: "calendar", selected: model.filters.range == .custom) {
                    if model.filters.range != .custom {
                        model.filters.customFrom = model.today.firstOfMonth()
                        model.filters.customTo = model.today
                        model.filters.range = .custom
                    }
                    showFilters = true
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
                .font(.system(size: 14, weight: .semibold))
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

struct HistoryFiltersSheet: View {
    @ObservedObject var store: FinanceStore
    @Binding var filters: HistoryFilters
    let today: Day

    @Environment(\.dismiss) private var dismiss

    private var categoryChoices: [FinanceCategory] {
        if filters.type == "adjustment" { return [] }
        return store.categories.filter {
            $0.children.isEmpty && (filters.type.isEmpty || ($0.type ?? "expense") == filters.type)
        }
    }

    private var fromBinding: Binding<Date> {
        Binding<Date>(
            get: { (filters.customFrom ?? today.firstOfMonth()).date() },
            set: { filters.customFrom = Day(date: $0) }
        )
    }

    private var toBinding: Binding<Date> {
        Binding<Date>(
            get: { (filters.customTo ?? today).date() },
            set: { filters.customTo = Day(date: $0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tipo") {
                    Picker("Tipo", selection: $filters.type) {
                        ForEach(HistoryFilters.typeOptions) { Text($0.label).tag($0.id) }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: filters.type) { _ in filters.categoryId = "" }
                }
                Section("Fechas") {
                    Picker("Rango", selection: $filters.range) {
                        ForEach(HistoryRange.allCases) { Text($0.label).tag($0) }
                    }
                    if filters.range == .custom {
                        DatePicker("Desde", selection: fromBinding, displayedComponents: .date)
                        DatePicker("Hasta", selection: toBinding, displayedComponents: .date)
                    }
                }
                Section("Cuenta y categoría") {
                    Picker("Cuenta", selection: $filters.accountId) {
                        Text("Todas las cuentas").tag("")
                        ForEach(store.activeAccounts) { Text($0.name).tag($0.id) }
                    }
                    Picker("Categoría", selection: $filters.categoryId) {
                        Text("Todas las categorías").tag("")
                        ForEach(categoryChoices) { Text(store.categoryLabel($0)).tag($0.id) }
                    }
                }
                Section("Importe") {
                    TextField("Mínimo", text: $filters.amountMin).keyboardType(.decimalPad)
                    TextField("Máximo", text: $filters.amountMax).keyboardType(.decimalPad)
                }
                Section("Orden") {
                    Picker("Orden", selection: $filters.sort) {
                        ForEach(HistorySort.allCases) { Text($0.label).tag($0) }
                    }
                }
                if filters.activeFilterCount > 0 {
                    Section {
                        Button("Limpiar filtros", role: .destructive) { filters.clearFilters() }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .navigationTitle("Filtros")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() }.fontWeight(.semibold) }
            }
        }
    }
}
#endif
