#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class TransactionsModel: ObservableObject {
    @Published var monthOffset = 0
    @Published var kind: TransactionKind?
    @Published var search = ""
    @Published private(set) var sections: [DaySection] = []
    @Published private(set) var totals: Totals = .zero
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    let today = Day.today()

    var month: Day { today.firstOfMonth(offset: monthOffset) }

    func load(client: FinanceClient) async {
        if !search.isEmpty {
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
        }
        isLoading = true
        defer { isLoading = false }
        let bounds = TransactionList.monthBounds(month)
        let filter = TransactionFilter(from: bounds.from, to: bounds.to, type: kind?.rawValue, search: search)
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

private struct TransactionsKey: Hashable {
    let offset: Int
    let kind: String
    let search: String
    let revision: Int
}

struct TransactionsView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model = TransactionsModel()
    let onClose: () -> Void

    @State private var showNew = false
    @State private var editing: FinanceTransaction?

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Movimientos", onClose: onClose, onAdd: { showNew = true })
                    monthBar
                    filters
                    summary
                    if let message = model.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(FinanceStyle.expense)
                    }
                    if model.sections.isEmpty && !model.isLoading {
                        Text("No hay movimientos con estos filtros.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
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
        .task(id: TransactionsKey(offset: model.monthOffset, kind: model.kind?.rawValue ?? "", search: model.search, revision: store.revision)) {
            await model.load(client: store.client)
        }
        .sheet(isPresented: $showNew) { TransactionFormView(store: store) }
        .sheet(item: $editing) { tx in TransactionFormView(store: store, editing: tx) }
    }

    private var monthBar: some View {
        HStack {
            Button { model.monthOffset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                .buttonStyle(.plain)
            Spacer()
            Text(model.month.monthTitle).font(.subheadline.weight(.semibold))
            Spacer()
            Button { model.monthOffset += 1 } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                .buttonStyle(.plain)
                .disabled(model.monthOffset >= 0)
        }
        .padding(.horizontal, 6)
        .glassCapsule()
    }

    private var filters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Buscar", text: $model.search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !model.search.isEmpty {
                    Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassCapsule()

            HStack(spacing: 8) {
                chip("Todos", selected: model.kind == nil) { model.kind = nil }
                ForEach(TransactionKind.allCases) { kind in
                    chip(kind.label, selected: model.kind == kind) { model.kind = kind }
                }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .background(Capsule().fill(selected ? Color.primary.opacity(0.12) : Color.clear))
        }
        .buttonStyle(.plain)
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
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(Money.format(value))
                .font(.system(size: 14, weight: .bold, design: .rounded))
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
                    .foregroundStyle(.secondary)
                Spacer()
                Text(Money.format(section.net))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(section.items.enumerated()), id: \.element.id) { index, tx in
                    Button { editing = tx } label: { row(tx) }
                        .buttonStyle(.plain)
                    if index < section.items.count - 1 { Divider().padding(.leading, 56) }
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
                Text(subtitle(tx)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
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
        return tx.type == "transfer" ? "Transferencia" : "Movimiento"
    }

    private func subtitle(_ tx: FinanceTransaction) -> String {
        var parts = [store.accountName(tx.accountId)]
        if tx.type == "transfer", let to = tx.transferToAccountId { parts.append("→ " + store.accountName(to)) }
        if let name = store.categoryName(tx.categoryId), tx.note?.isEmpty == false { parts.append(name) }
        return parts.joined(separator: " · ")
    }

    private func amount(_ tx: FinanceTransaction) -> String {
        let value = Money.format(tx.amount, currency: tx.currency)
        switch tx.type {
        case "expense": return "−" + value
        case "income": return "+" + value
        default: return value
        }
    }

    private func icon(_ tx: FinanceTransaction) -> String {
        switch tx.type {
        case "income": return "arrow.down.left"
        case "expense": return "arrow.up.right"
        default: return "arrow.left.arrow.right"
        }
    }

    private func color(_ tx: FinanceTransaction) -> Color {
        switch tx.type {
        case "income": return FinanceStyle.income
        case "expense": return FinanceStyle.expense
        default: return FinanceStyle.liquid
        }
    }
}
#endif
