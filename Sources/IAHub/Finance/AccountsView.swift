#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

struct AccountsView: View {
    @ObservedObject var store: FinanceStore
    let onClose: () -> Void

    @State private var showNew = false
    @State private var editing: Account?
    @State private var showArchived = false

    private var active: [Account] { store.accounts.filter { !$0.isArchived } }
    private var archived: [Account] { store.accounts.filter(\.isArchived) }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Cuentas", onClose: onClose, onAdd: { showNew = true })
                    totalCard
                    group("Líquido", active.filter(\.isLiquid))
                    group("Inversión", active.filter { !$0.isLiquid })
                    if !archived.isEmpty {
                        Button { showArchived.toggle() } label: {
                            HStack {
                                Text("Archivadas (\(archived.count))").font(.footnote.weight(.semibold))
                                Spacer()
                                Image(systemName: showArchived ? "chevron.up" : "chevron.down").font(.footnote)
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        if showArchived { group(nil, archived) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.loadReference() }
        }
        .sheet(isPresented: $showNew) { AccountFormView(store: store) }
        .sheet(item: $editing) { account in AccountFormView(store: store, editing: account) }
    }

    private var totalCard: some View {
        let total = active.reduce(0) { $0 + $1.balance }
        return VStack(alignment: .leading, spacing: 6) {
            Text("SALDO TOTAL").font(.caption2.weight(.semibold)).tracking(1.2).foregroundStyle(.secondary)
            Text(Money.format(total))
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    @ViewBuilder
    private func group(_ title: String?, _ accounts: [Account]) -> some View {
        if !accounts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if let title {
                    HStack {
                        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Text(Money.format(accounts.reduce(0) { $0 + $1.balance }))
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Array(accounts.enumerated()), id: \.element.id) { index, account in
                        Button { editing = account } label: { row(account) }
                            .buttonStyle(.plain)
                        if index < accounts.count - 1 { Divider().padding(.leading, 56) }
                    }
                }
                .padding(.horizontal, 14)
                .glassCard(radius: 22)
            }
        }
    }

    private func row(_ account: Account) -> some View {
        HStack(spacing: 12) {
            Image(systemName: AccountKinds.icon(account.type))
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .foregroundStyle(account.isLiquid ? FinanceStyle.liquid : FinanceStyle.investment)
                .background(Circle().fill((account.isLiquid ? FinanceStyle.liquid : FinanceStyle.investment).opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).font(.subheadline)
                Text([account.entity, AccountKinds.label(account.type)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(Money.format(account.balance, currency: account.currency))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(account.balance < 0 ? FinanceStyle.expense : Color.primary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct AccountFormView: View {
    @ObservedObject var store: FinanceStore
    let editing: Account?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var type: String
    @State private var entity: String
    @State private var balanceText = ""
    @State private var archived: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false

    init(store: FinanceStore, editing: Account? = nil) {
        self.store = store
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _type = State(initialValue: editing?.type ?? "bank")
        _entity = State(initialValue: editing?.entity ?? "")
        _archived = State(initialValue: editing?.isArchived ?? false)
    }

    private var balance: Double? {
        if balanceText.isEmpty { return 0 }
        return Double(balanceText.replacingOccurrences(of: ",", with: "."))
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (editing != nil || balance != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $name)
                    Picker("Tipo", selection: $type) {
                        ForEach(AccountKinds.all, id: \.key) { Text($0.label).tag($0.key) }
                    }
                    TextField("Entidad (opcional)", text: $entity)
                }
                if editing == nil {
                    Section("Saldo inicial") {
                        TextField("0,00", text: $balanceText).keyboardType(.numbersAndPunctuation)
                    }
                } else {
                    Section {
                        Toggle("Archivada", isOn: $archived)
                        Button("Eliminar cuenta", role: .destructive) { confirmDelete = true }
                    }
                }
                if let errorMessage {
                    Section { Text(errorMessage).font(.footnote).foregroundStyle(FinanceStyle.expense) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .navigationTitle(editing == nil ? "Nueva cuenta" : "Editar cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        if isSaving { ProgressView() } else { Text("Guardar").fontWeight(.semibold) }
                    }
                    .disabled(!isValid || isSaving)
                }
            }
            .confirmationDialog("¿Eliminar esta cuenta?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive, action: remove)
                Button("Cancelar", role: .cancel) {}
            }
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        let cleanEntity = entity.trimmingCharacters(in: .whitespaces)
        Task {
            defer { isSaving = false }
            do {
                if let editing {
                    try await store.client.updateAccount(
                        id: editing.id,
                        changes: AccountChanges(name: cleanName, type: type, entity: cleanEntity, isArchived: archived)
                    )
                } else {
                    try await store.client.createAccount(
                        NewAccount(name: cleanName, type: type, entity: cleanEntity.isEmpty ? nil : cleanEntity, balance: balance ?? 0)
                    )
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
                try await store.client.deleteAccount(id: editing.id)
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
