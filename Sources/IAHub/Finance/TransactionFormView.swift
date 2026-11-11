#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

private enum FormPicker: Int, Identifiable {
    case account
    case destination
    case category
    case date

    var id: Int { rawValue }
}

struct TransactionFormView: View {
    @ObservedObject var store: FinanceStore
    let editing: FinanceTransaction?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: TransactionDraft
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false
    @State private var picker: FormPicker?
    @State private var contentHeight: CGFloat = 560
    @State private var hasProperty = false
    @FocusState private var conceptFocused: Bool

    init(store: FinanceStore, editing: FinanceTransaction? = nil) {
        self.store = store
        self.editing = editing
        if let editing {
            var d = TransactionDraft(editing: editing)
            d.hasTransferCategories = !store.categoryOptions(for: .transfer).isEmpty
            _draft = State(initialValue: d)
        } else {
            var d = TransactionDraft(day: Day.today())
            d.hasTransferCategories = !store.categoryOptions(for: .transfer).isEmpty
            _draft = State(initialValue: d)
        }
    }

    private var showsCategory: Bool {
        switch draft.kind {
        case .adjustment: return false
        case .transfer: return draft.hasTransferCategories
        case .expense, .income: return true
        }
    }

    private var amountTint: Color {
        switch draft.kind {
        case .expense: return FinanceStyle.expense
        case .income: return FinanceStyle.income
        case .transfer, .adjustment: return Palette.textPrimary
        }
    }

    private var defaultNote: String? {
        draft.categoryId.isEmpty ? nil : store.categoryName(draft.categoryId)
    }

    private func accountLabel(_ id: String) -> String? {
        id.isEmpty ? nil : store.accounts.first { $0.id == id }?.name
    }

    private var categoryLabel: String? {
        draft.categoryId.isEmpty ? nil : store.categoryName(draft.categoryId)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                SoftSegmented(
                    options: TransactionKind.allCases.map { (key: $0, label: $0.label) },
                    selection: $draft.kind
                )
                .frame(maxWidth: 320)

                AmountField(
                    text: $draft.amountText,
                    tint: amountTint,
                    negative: draft.kind == .adjustment ? $draft.adjustmentNegative : nil
                )

                conceptField
                fields

                if let message = errorMessage ?? (draft.amountText.isEmpty ? nil : draft.problem) {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(FinanceStyle.expense)
                        .multilineTextAlignment(.center)
                }

                actions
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
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(contentHeight + 8)])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .onChange(of: draft.kind) { _ in
            draft.keepCategory(in: store.categoryOptions(for: draft.kind).map(\.id))
        }
        .onChange(of: store.categories) { _ in
            draft.hasTransferCategories = !store.categoryOptions(for: .transfer).isEmpty
        }
        .task {
            guard editing != nil else { return }
            if let id = (try? await store.client.propertyOverview())?.property?.id {
                hasProperty = true
                if draft.propertyId.isEmpty { draft.propertyId = id }
            }
        }
        .sheet(item: $picker) { item in
            pickerSheet(item)
        }
        .confirmationDialog("¿Eliminar este movimiento?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive, action: remove)
            Button("Cancelar", role: .cancel) {}
        }
    }

    private var conceptField: some View {
        VStack(spacing: 6) {
            TextField(
                "Concepto",
                text: $draft.note,
                prompt: Text("Concepto").foregroundColor(Palette.textTertiary.opacity(0.7))
            )
            .font(.system(size: 16))
            .multilineTextAlignment(.center)
            .focused($conceptFocused)
            .submitLabel(.done)
            .underlined(active: conceptFocused)

            if editing == nil, draft.note.trimmingCharacters(in: .whitespaces).isEmpty, let name = defaultNote {
                Text("Se guardará como “\(name)”")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textTertiary)
            }
        }
    }

    private var verticalRule: some View {
        Rectangle().fill(Palette.glassBorder).frame(width: 1)
    }

    private var fields: some View {
        VStack(spacing: 0) {
            Hairline()

            if draft.kind == .transfer {
                transferRow
            } else {
                accountRow
            }

            Hairline()

            FieldRow(symbol: "calendar") {
                PickerButton(placeholder: "Fecha", value: DayLabel.text(draft.day)) { picker = .date }
            }

            if editing == nil {
                Hairline()

                FieldRow(symbol: "repeat") {
                    Text("Recurrente")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer(minLength: 0)
                    SquareCheck(isOn: $draft.isRecurring)
                }
                .padding(.vertical, 13)

                if draft.isRecurring { recurringOptions }
            }

            if editing != nil, hasProperty, draft.kind == .expense {
                Hairline()
                FieldRow(symbol: "house") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                        ChipChoice(title: "No es piso", active: draft.propertyPhase.isEmpty) { draft.propertyPhase = "" }
                        ForEach(PropertyPhases.all) { phase in
                            ChipChoice(title: phase.label, active: draft.propertyPhase == phase.id) { draft.propertyPhase = phase.id }
                        }
                    }
                }
                .padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 12)
        .animation(.easeInOut(duration: 0.2), value: draft.isRecurring)
    }

    private var accountRow: some View {
        HStack(spacing: 0) {
            FieldRow(symbol: "wallet.pass") {
                PickerButton(placeholder: "Cuenta", value: accountLabel(draft.accountId)) { picker = .account }
            }
            .frame(maxWidth: .infinity)

            if showsCategory {
                verticalRule
                FieldRow(symbol: "tag") {
                    PickerButton(placeholder: "Categoría", value: categoryLabel) { picker = .category }
                }
                .padding(.leading, 12)
                .frame(maxWidth: .infinity)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var transferRow: some View {
        HStack(spacing: 0) {
            PickerButton(placeholder: "Origen", value: accountLabel(draft.accountId), centered: true) { picker = .account }
            verticalRule
            PickerButton(placeholder: "Destino", value: accountLabel(draft.transferToAccountId), centered: true) { picker = .destination }
            if showsCategory {
                verticalRule
                PickerButton(placeholder: "Categoría", value: categoryLabel, centered: true) { picker = .category }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var recurringOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Text("Cada")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.top, 6)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], spacing: 6) {
                    ForEach(Recurrence.all) { option in
                        ChipChoice(title: option.chip, active: draft.recurrence == option.id) {
                            draft.recurrence = option.id
                        }
                    }
                }
            }
            HStack {
                Text("Estimado (importe no fijo)")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                Spacer(minLength: 0)
                SquareCheck(isOn: $draft.estimated)
            }
            .padding(.vertical, 6)
        }
        .padding(.leading, 30)
        .padding(.bottom, 8)
    }

    private var actions: some View {
        HStack(spacing: 16) {
            if editing != nil {
                RoundButton(symbol: "trash", label: "Eliminar movimiento", danger: true) { confirmDelete = true }
            }
            RoundButton(
                symbol: "checkmark",
                label: editing == nil ? "Añadir movimiento" : "Guardar cambios",
                disabled: !draft.isValid,
                saving: isSaving,
                action: save
            )
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func pickerSheet(_ item: FormPicker) -> some View {
        switch item {
        case .account:
            GridPickerSheet(
                sections: PickerSections.accounts(
                    store.activeAccounts,
                    excluding: draft.kind == .transfer && !draft.transferToAccountId.isEmpty ? draft.transferToAccountId : nil
                ),
                selected: draft.accountId
            ) { draft.accountId = $0 }
        case .destination:
            GridPickerSheet(
                sections: PickerSections.accounts(
                    store.activeAccounts,
                    excluding: draft.accountId.isEmpty ? nil : draft.accountId
                ),
                selected: draft.transferToAccountId
            ) { draft.transferToAccountId = $0 }
        case .category:
            GridPickerSheet(
                sections: PickerSections.categories(
                    store.categoryTree,
                    kind: draft.kind,
                    required: store.categoryRequired(for: draft.kind)
                ),
                selected: draft.categoryId,
                compact: true
            ) { draft.categoryId = $0 }
        case .date:
            DateSheet(day: $draft.day)
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                if let editing, let changes = draft.makeChanges() {
                    try await store.client.updateTransaction(id: editing.id, changes: changes)
                } else if let new = draft.makeNew(defaultNote: defaultNote) {
                    try await store.client.createTransaction(new)
                } else {
                    return
                }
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
        guard let editing else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.client.deleteTransaction(id: editing.id)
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
