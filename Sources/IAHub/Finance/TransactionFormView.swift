#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

struct TransactionFormView: View {
    @ObservedObject var store: FinanceStore
    let editing: FinanceTransaction?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: TransactionDraft
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false

    init(store: FinanceStore, editing: FinanceTransaction? = nil) {
        self.store = store
        self.editing = editing
        if let editing {
            var d = TransactionDraft(editing: editing)
            d.hasTransferCategories = !store.categoryOptions(for: .transfer).isEmpty
            _draft = State(initialValue: d)
        } else {
            var d = TransactionDraft(day: Day.today())
            d.accountId = store.activeAccounts.first?.id ?? ""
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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo", selection: $draft.kind) {
                        ForEach(TransactionKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    if draft.kind == .adjustment {
                        Picker("Signo", selection: $draft.adjustmentNegative) {
                            Text("Sumar al saldo").tag(false)
                            Text("Restar al saldo").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    TextField("0,00", text: $draft.amountText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                }

                Section {
                    Picker(draft.kind == .transfer ? "Origen" : "Cuenta", selection: $draft.accountId) {
                        ForEach(store.activeAccounts) { Text($0.name).tag($0.id) }
                    }
                    if draft.kind == .transfer {
                        Picker("Destino", selection: $draft.transferToAccountId) {
                            Text("Elegir").tag("")
                            ForEach(store.activeAccounts) { Text($0.name).tag($0.id) }
                        }
                    }
                    if showsCategory {
                        Picker("Categoría", selection: $draft.categoryId) {
                            if draft.categoryId.isEmpty { Text("Elegir").tag("") }
                            ForEach(store.categoryOptions(for: draft.kind)) {
                                Text(store.categoryLabel($0)).tag($0.id)
                            }
                        }
                    }
                }

                Section {
                    DatePicker("Fecha", selection: $draft.day.asDate, displayedComponents: .date)
                    TextField("Concepto", text: $draft.note)
                } footer: {
                    if editing == nil, draft.note.trimmingCharacters(in: .whitespaces).isEmpty, let name = defaultNote {
                        Text("Se guardará como “\(name)”")
                    }
                }

                if editing == nil {
                    Section {
                        Toggle("Recurrente", isOn: $draft.isRecurring)
                        if draft.isRecurring {
                            Picker("Cada", selection: $draft.recurrence) {
                                ForEach(Recurrence.all) { Text($0.chip).tag($0.id) }
                            }
                            Toggle("Estimado (importe no fijo)", isOn: $draft.estimated)
                        }
                    }
                }

                if let message = errorMessage ?? (draft.amountText.isEmpty ? nil : draft.problem) {
                    Section { Text(message).font(.footnote).foregroundStyle(FinanceStyle.expense) }
                }

                if editing != nil {
                    Section {
                        Button("Eliminar movimiento", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .onChange(of: draft.kind) { _ in
                draft.keepCategory(in: store.categoryOptions(for: draft.kind).map(\.id))
            }
            .onChange(of: store.categories) { _ in
                draft.hasTransferCategories = !store.categoryOptions(for: .transfer).isEmpty
            }
            .navigationTitle(editing == nil ? "Nuevo movimiento" : "Editar movimiento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        if isSaving { ProgressView() } else { Text("Guardar").fontWeight(.semibold) }
                    }
                    .disabled(!draft.isValid || isSaving)
                }
            }
            .confirmationDialog("¿Eliminar este movimiento?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive, action: remove)
                Button("Cancelar", role: .cancel) {}
            }
        }
    }

    private var defaultNote: String? {
        draft.categoryId.isEmpty ? nil : store.categoryName(draft.categoryId)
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
