#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import FinanceKit

@MainActor
final class BudgetsModel: ObservableObject {
    @Published var monthOffset = 0
    @Published var historyMonths = 6
    @Published private(set) var budgets: [Budget] = []
    @Published private(set) var history: [BudgetHistoryRow] = []
    @Published private(set) var loaded = false
    @Published var errorMessage: String?

    let today = Day.today()

    var viewKey: String { MonthKey.shift(MonthKey.current(today: today), by: monthOffset) }
    var viewLabel: String { MonthKey.label(viewKey) }

    func load(client: FinanceClient) async {
        let parts = MonthKey.parts(viewKey) ?? (year: today.year, month: today.month)
        do {
            let result = try await client.budgets(year: parts.year, month: parts.month)
            if Task.isCancelled { return }
            budgets = result
            errorMessage = nil
        } catch let error as FinanceError {
            if Task.isCancelled { return }
            errorMessage = error.errorDescription
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudieron cargar los presupuestos."
        }
        loaded = true
    }

    func loadHistory(client: FinanceClient) async {
        do {
            let rows = try await client.budgetHistory(months: historyMonths)
            if Task.isCancelled { return }
            history = rows
        } catch {
            if Task.isCancelled { return }
        }
    }
}

private struct BudgetsKey: Hashable {
    let offset: Int
    let revision: Int
}

private struct HistoryKey: Hashable {
    let months: Int
    let revision: Int
}

struct BudgetsView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model = BudgetsModel()
    @AppStorage("finance.hidden") private var hidden = false
    let onClose: () -> Void

    @State private var showNew = false
    @State private var editing: Budget?
    @State private var pendingDelete: Budget?
    @State private var actionError: String?

    private var available: [FinanceCategory] {
        store.categories.filter { category in !model.budgets.contains { $0.categoryId == category.id } }
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Presupuestos", onClose: onClose, onAdd: { showNew = true })
                    Text("Límites mensuales por categoría · \(model.viewLabel)")
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                    MonthBar(
                        title: MonthKey.shortLabel(model.viewKey),
                        canGoForward: true,
                        onBack: { model.monthOffset -= 1 },
                        onForward: { model.monthOffset += 1 }
                    )
                    ErrorLine(message: model.errorMessage ?? actionError)
                    if model.loaded && model.budgets.isEmpty && model.errorMessage == nil {
                        Text("No hay presupuestos para \(model.viewLabel). Define un límite mensual para controlar una categoría.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .padding(.top, 10)
                    }
                    if !model.budgets.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(model.budgets.enumerated()), id: \.element.identity) { index, budget in
                                card(budget)
                                if index < model.budgets.count - 1 { Hairline() }
                            }
                        }
                        .padding(.horizontal, 14)
                        .glassCard()
                    }
                    if !model.history.isEmpty { historyCard }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .pageColumn()
            }
            .refreshable { await model.load(client: store.client) }
        }
        .task(id: BudgetsKey(offset: model.monthOffset, revision: store.revision)) {
            await model.load(client: store.client)
        }
        .task(id: HistoryKey(months: model.historyMonths, revision: store.revision)) {
            await model.loadHistory(client: store.client)
        }
        .sheet(isPresented: $showNew) {
            BudgetFormSheet(store: store, periodKey: model.viewKey, periodLabel: model.viewLabel, editing: nil, available: available)
        }
        .sheet(item: $editing) { budget in
            BudgetFormSheet(store: store, periodKey: model.viewKey, periodLabel: model.viewLabel, editing: budget, available: available)
        }
        .confirmationDialog("¿Eliminar este presupuesto?", isPresented: deleteBinding, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                if let budget = pendingDelete { delete(budget) }
            }
            Button("Cancelar", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Se quitará el límite de esta categoría.")
        }
    }

    private var deleteBinding: Binding<Bool> {
        Binding<Bool>(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func delete(_ budget: Budget) {
        guard let id = budget.id else { return }
        pendingDelete = nil
        actionError = nil
        Task {
            do {
                try await store.client.deleteBudget(id: id)
                store.didMutate()
            } catch let error as FinanceError {
                actionError = error.errorDescription
            } catch {
                actionError = "No se pudo eliminar."
            }
        }
    }

    private func card(_ budget: Budget) -> some View {
        let level = budget.level
        let tint = BudgetStyle.color(level)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { editing = budget } label: {
                    HStack(spacing: 8) {
                        Text(budget.categoryName).font(.subheadline.weight(.medium)).lineLimit(1)
                        if let alias = budget.alias, !alias.isEmpty { badge(alias, color: Palette.textSecondary) }
                        if budget.inherited { badge("heredado", color: Palette.textSecondary) }
                        badge("\(BudgetRules.percent(budget.progress))%", color: tint)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if !budget.inherited {
                    Button { pendingDelete = budget } label: {
                        Image(systemName: "xmark").font(.caption.weight(.light)).foregroundStyle(Palette.textSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Eliminar presupuesto")
                }
            }
            HStack(spacing: 12) {
                ProgressBar(value: budget.progress, tint: tint)
                HStack(spacing: 0) {
                    Text(Money.format(budget.spent, hidden: hidden))
                        .foregroundStyle(level == .over ? FinanceStyle.expense : Palette.textPrimary)
                    Text(" / " + Money.format(budget.amount, hidden: hidden)).foregroundStyle(Palette.textSecondary)
                }
                .font(.caption)
                .monospacedDigit()
                .fixedSize()
            }
            Text(status(budget, level: level))
                .font(.caption)
                .foregroundStyle(level == .ok ? Palette.textSecondary : tint)
        }
        .padding(.vertical, 12)
    }

    private func status(_ budget: Budget, level: BudgetLevel) -> String {
        switch level {
        case .over: return "Superado por " + Money.format(budget.spent - budget.amount, hidden: hidden)
        case .warn: return "Cerca del límite · quedan " + Money.format(budget.remaining, hidden: hidden)
        case .ok: return "Quedan " + Money.format(budget.remaining, hidden: hidden)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(Capsule().fill(color.opacity(0.15)))
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CaptionLabel(text: "Histórico")
                Spacer()
                SoftChip(title: "6 meses", selected: model.historyMonths == 6) { model.historyMonths = 6 }
                SoftChip(title: "12 meses", selected: model.historyMonths == 12) { model.historyMonths = 12 }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("Categoría").font(.caption2.weight(.semibold)).foregroundStyle(Palette.textSecondary).frame(width: 110, alignment: .leading)
                        ForEach(model.history.first?.series ?? []) { point in
                            Text(MonthKey.shortLabel(point.month))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(point.month == MonthKey.current(today: model.today) ? Palette.textPrimary : Palette.textSecondary)
                                .frame(width: 64)
                        }
                    }
                    ForEach(model.history) { row in
                        HStack(spacing: 6) {
                            Text(row.categoryName).font(.caption.weight(.medium)).lineLimit(1).frame(width: 110, alignment: .leading)
                            ForEach(row.series) { point in historyCell(point) }
                        }
                    }
                }
            }
        }
        .padding(18)
        .glassCard()
    }

    private func historyCell(_ point: BudgetHistoryPoint) -> some View {
        let color = BudgetStyle.color(point.level)
        return VStack(spacing: 1) {
            Text("\(point.percent)%").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(color)
            Text(Money.format(point.spent, hidden: hidden)).hubFont(\.micro).foregroundStyle(Palette.textSecondary)
            if point.amount > 0 {
                Text("tope " + Money.format(point.amount, hidden: hidden)).hubFont(\.micro).foregroundStyle(Palette.textTertiary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.vertical, 4)
        .frame(width: 64)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.sm, style: .continuous).fill(color.opacity(0.14)))
    }
}

struct BudgetFormSheet: View {
    @ObservedObject var store: FinanceStore
    let periodKey: String
    let periodLabel: String
    let editing: Budget?
    let available: [FinanceCategory]

    @Environment(\.dismiss) private var dismiss
    @State private var amountText: String
    @State private var alias: String
    @State private var categoryId = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false
    @State private var pickingCategory = false

    init(store: FinanceStore, periodKey: String, periodLabel: String, editing: Budget?, available: [FinanceCategory]) {
        self.store = store
        self.periodKey = periodKey
        self.periodLabel = periodLabel
        self.editing = editing
        self.available = available
        _amountText = State(initialValue: editing.map { Money.editableText($0.amount) } ?? "")
        _alias = State(initialValue: editing?.alias ?? "")
    }

    private var amountHeader: String {
        var text = "Límite mensual · " + (editing?.categoryName ?? periodLabel)
        if editing?.inherited == true { text += " (heredado)" }
        return text
    }

    private var amountValid: Bool { Money.parse(amountText) != nil }
    private var canSave: Bool { amountValid && (editing != nil || !categoryId.isEmpty) && !isSaving }

    private var categoryLabel: String? {
        categoryId.isEmpty ? nil : available.first { $0.id == categoryId }.map { store.categoryLabel($0) }
    }

    private var note: String? {
        if editing == nil && available.isEmpty { return "Todas las categorías ya tienen presupuesto para este mes." }
        if editing?.inherited == true { return "Al guardar crearás un límite propio para \(periodLabel), sin afectar a los meses anteriores." }
        if editing == nil { return "Se aplicará a \(periodLabel). Los meses posteriores heredarán este límite hasta que lo cambies." }
        return nil
    }

    var body: some View {
        FormSheet {
            VStack(spacing: 2) {
                AmountField(text: $amountText, tint: Palette.textPrimary)
                FormCaption(text: amountHeader)
            }
            UnderlineField(placeholder: "Alias (opcional)", text: $alias)
            if editing == nil {
                VStack(spacing: 0) {
                    Hairline()
                    FieldRow(symbol: "tag") {
                        PickerButton(placeholder: "Categoría", value: categoryLabel) { pickingCategory = true }
                    }
                }
                .padding(.horizontal, 12)
            }
            if let note { FormCaption(text: note) }
            FormError(message: errorMessage)
            HStack(spacing: 16) {
                if let editing, !editing.inherited {
                    RoundButton(symbol: "trash", label: "Eliminar presupuesto", danger: true) { confirmDelete = true }
                }
                RoundButton(symbol: "checkmark", label: "Guardar", disabled: !canSave, saving: isSaving, action: save)
            }
            .padding(.top, 4)
        }
        .sheet(isPresented: $pickingCategory) {
            GridPickerSheet(
                sections: [
                    GridPickerSection(
                        id: "available",
                        title: nil,
                        items: available.map { GridPickerItem(id: $0.id, label: store.categoryLabel($0), icon: .category($0.icon)) }
                    ),
                ],
                selected: categoryId,
                compact: true
            ) { categoryId = $0 }
        }
        .confirmationDialog("¿Eliminar este presupuesto?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive, action: remove)
            Button("Cancelar", role: .cancel) {}
        }
    }

    private func save() {
        guard let amount = Money.parse(amountText) else { return }
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = BudgetUpsert(
            categoryId: editing?.categoryId ?? categoryId,
            periodKey: periodKey,
            amount: amount,
            alias: trimmed.isEmpty ? nil : trimmed
        )
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.client.upsertBudget(request)
                store.didMutate()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo guardar."
            }
        }
    }

    private func remove() {
        guard let id = editing?.id else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.client.deleteBudget(id: id)
                store.didMutate()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo eliminar."
            }
        }
    }
}
#endif
