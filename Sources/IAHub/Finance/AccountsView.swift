#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit

private struct AccountGroupDef: Identifiable {
    let id: String
    let title: String
    let types: [String]
}

private struct AccountSection: Identifiable {
    let id: String
    let title: String
    let accounts: [Account]
}

private let accountGroups = [
    AccountGroupDef(id: "liquid", title: "Líquido", types: ["bank", "cash", "card"]),
    AccountGroupDef(id: "investment", title: "Inversión", types: ["investment", "crypto"]),
]

private func accountNote(_ account: Account) -> (badge: String, detail: String)? {
    account.name.trimmingCharacters(in: .whitespaces).lowercased() == "trade republic cash"
        ? (badge: "2,25%", detail: "remunerada · interés día 1")
        : nil
}

struct AccountsView: View {
    @ObservedObject var store: FinanceStore
    @AppStorage("finance.hidden") private var hidden = false
    let onClose: () -> Void

    @State private var showNew = false
    @State private var detail: Account?
    @State private var showArchived = false

    private var active: [Account] { store.accounts.filter { !$0.isArchived } }
    private var archived: [Account] { store.accounts.filter(\.isArchived) }

    private var groups: [AccountSection] {
        var used = Set<String>()
        var result: [AccountSection] = []
        for group in accountGroups {
            let list = active.filter { group.types.contains($0.type) }
            list.forEach { used.insert($0.id) }
            result.append(AccountSection(id: group.id, title: group.title, accounts: list))
        }
        result.append(AccountSection(id: "other", title: "Otras cuentas", accounts: active.filter { !used.contains($0.id) }))
        return result.filter { !$0.accounts.isEmpty }
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    FinanceHeader(title: "Cuentas", onClose: onClose, onAdd: { showNew = true })
                    Text("Tus cuentas por categoría").font(.footnote).foregroundStyle(Palette.textSecondary)
                    if active.isEmpty && store.accounts.isEmpty {
                        Text("Todavía no tienes cuentas. Añade la primera con el botón +.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .padding(.top, 20)
                    }
                    ForEach(groups) { group in
                        groupView(title: group.title, accounts: group.accounts)
                    }
                    if !archived.isEmpty {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { showArchived.toggle() } } label: {
                            HStack {
                                Text("Archivadas (\(archived.count))").font(.footnote.weight(.semibold))
                                Spacer()
                                Image(systemName: showArchived ? "chevron.up" : "chevron.down").font(.footnote)
                            }
                            .foregroundStyle(Palette.textSecondary)
                        }
                        .buttonStyle(.plain)
                        if showArchived { groupView(title: nil, accounts: archived) }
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
        .sheet(item: $detail) { account in AccountDetailSheet(store: store, account: account) }
    }

    @ViewBuilder
    private func groupView(title: String?, accounts: [Account]) -> some View {
        if !accounts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if let title {
                    HStack {
                        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                        Spacer()
                        Text("\(accounts.count) \(accounts.count == 1 ? "cuenta" : "cuentas")")
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                        Text(Money.format(accounts.reduce(0) { $0 + $1.balance }, hidden: hidden))
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Array(accounts.enumerated()), id: \.element.id) { index, account in
                        Button { detail = account } label: { row(account) }
                            .buttonStyle(.plain)
                        if index < accounts.count - 1 { Hairline().padding(.leading, 56) }
                    }
                }
                .padding(.horizontal, 14)
                .glassCard(radius: 22)
            }
        }
    }

    private func row(_ account: Account) -> some View {
        let tint = account.isLiquid ? FinanceStyle.liquid : FinanceStyle.investment
        let note = accountNote(account)
        let entity = (account.entity ?? "").isEmpty ? "Sin entidad" : (account.entity ?? "")
        return HStack(spacing: 12) {
            Image(systemName: AccountKinds.icon(account.type))
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .foregroundStyle(tint)
                .background(Circle().fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(account.name).font(.subheadline).lineLimit(1)
                    if let note {
                        Text(note.badge)
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .foregroundStyle(FinanceStyle.income)
                            .background(Capsule().fill(FinanceStyle.income.opacity(0.14)))
                    }
                }
                Text(entity + " · " + (note?.detail ?? AccountKinds.label(account.type)))
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(Money.format(account.balance, currency: account.currency, hidden: hidden))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(account.balance < 0 ? FinanceStyle.expense : Palette.textPrimary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct BalancePoint: Identifiable {
    let date: Date
    let balance: Double

    var id: Date { date }
}

struct AccountDetailSheet: View {
    @ObservedObject var store: FinanceStore
    let account: Account

    @Environment(\.dismiss) private var dismiss
    @AppStorage("finance.hidden") private var hidden = false
    @State private var tab = 0
    @State private var series: [AccountSeriesPoint] = []
    @State private var history: [FinanceTransaction] = []
    @State private var loadingSeries = true
    @State private var errorMessage: String?
    @State private var showEdit = false
    @State private var confirmArchive = false

    private var current: Account { store.accounts.first { $0.id == account.id } ?? account }

    private var points: [BalancePoint] {
        series.compactMap { point in
            Day(key: point.date).map { BalancePoint(date: $0.date(), balance: point.balance) }
        }
    }

    var body: some View {
        SheetContainer(title: current.name) {
            VStack(alignment: .leading, spacing: 16) {
                header
                Picker("Vista", selection: $tab) {
                    Text("Resumen").tag(0)
                    Text("Historial").tag(1)
                }
                .pickerStyle(.segmented)
                ErrorLine(message: errorMessage)
                if tab == 0 { overview } else { historyList }
            }
        }
        .task(id: StoreKey(revision: store.revision, balance: current.balance)) { await loadSeries() }
        .task(id: tab) { if tab == 1 { await loadHistory() } }
        .sheet(isPresented: $showEdit) { AccountFormView(store: store, editing: current) }
        .confirmationDialog("¿Archivar esta cuenta?", isPresented: $confirmArchive, titleVisibility: .visible) {
            Button("Archivar", role: .destructive, action: archive)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se archivará «\(current.name)». Podrás verla en Archivadas.")
        }
    }

    private struct StoreKey: Equatable {
        let revision: Int
        let balance: Double
    }

    private var header: some View {
        let tint = current.isLiquid ? FinanceStyle.liquid : FinanceStyle.investment
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: AccountKinds.icon(current.type))
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(tint)
                    .background(Circle().fill(tint.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(current.name).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer()
            }
            Text(Money.format(current.balance, currency: current.currency, hidden: hidden))
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(current.balance < 0 ? FinanceStyle.expense : Palette.textPrimary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            HStack(spacing: 8) {
                SoftChip(title: "Editar", systemImage: "pencil") { showEdit = true }
                SoftChip(title: "Archivar", systemImage: "archivebox") { confirmArchive = true }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var subtitle: String {
        let entity = (current.entity ?? "").isEmpty ? "Sin entidad" : (current.entity ?? "")
        return entity + " · " + AccountKinds.label(current.type)
    }

    @ViewBuilder
    private var overview: some View {
        VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: "Saldo del último año")
            if loadingSeries {
                ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            } else if points.count > 1 {
                Chart(points) { point in
                    AreaMark(x: .value("Fecha", point.date), y: .value("Saldo", point.balance))
                        .foregroundStyle(FinanceStyle.liquid.opacity(0.18))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Fecha", point.date), y: .value("Saldo", point.balance))
                        .foregroundStyle(FinanceStyle.liquid)
                        .interpolationMethod(.monotone)
                }
                .chartYAxis(hidden ? Visibility.hidden : Visibility.automatic)
                .frame(height: 200)
                HStack {
                    flow("Ingresos", series.reduce(0) { $0 + $1.income }, FinanceStyle.income)
                    flow("Gastos", series.reduce(0) { $0 + $1.expense }, FinanceStyle.expense)
                }
            } else {
                Text("Sin movimientos en este periodo")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func flow(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Palette.textSecondary)
            Text(Money.format(value, hidden: hidden))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var historyList: some View {
        if history.isEmpty {
            Text("Sin transacciones en esta cuenta")
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(history.enumerated()), id: \.element.id) { index, tx in
                    historyRow(tx)
                    if index < history.count - 1 { Hairline() }
                }
            }
            .padding(.horizontal, 14)
            .glassCard(radius: 22)
        }
    }

    private func historyRow(_ tx: FinanceTransaction) -> some View {
        let income = tx.type == "income"
        let category = store.categoryName(tx.categoryId)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tx.note.flatMap { $0.isEmpty ? nil : $0 } ?? category ?? "Movimiento")
                    .font(.subheadline)
                    .lineLimit(1)
                Text(shortDate(tx.day) + " · " + (category ?? "Sin categoría"))
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text((income ? "+" : "−") + Money.format(tx.amount, currency: tx.currency, hidden: hidden))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(income ? FinanceStyle.income : FinanceStyle.expense)
        }
        .padding(.vertical, 10)
    }

    private func shortDate(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return "\(day.day) \(Day.shortMonthNames[day.month - 1])"
    }

    private func loadSeries() async {
        loadingSeries = true
        defer { loadingSeries = false }
        let today = Day.today()
        let from = AccountSeries.oneYearBack(from: today)
        do {
            let page = try await store.client.transactionPage(
                filter: TransactionFilter(from: from.key, to: today.key, accountId: account.id, sortBy: "date", sortOrder: "asc"),
                page: 1
            )
            if Task.isCancelled { return }
            series = AccountSeries.build(transactions: page.items, balance: current.balance, from: from)
            errorMessage = nil
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudo cargar el detalle."
        }
    }

    private func loadHistory() async {
        do {
            let page = try await store.client.transactionPage(
                filter: TransactionFilter(accountId: account.id, sortBy: "date", sortOrder: "desc"),
                page: 1
            )
            if Task.isCancelled { return }
            history = page.items
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudo cargar el historial."
        }
    }

    private func archive() {
        Task {
            do {
                try await store.client.deleteAccount(id: account.id)
                store.didMutate()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo archivar."
            }
        }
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
                    TextField("Nombre de la cuenta", text: $name)
                    Picker("Tipo", selection: $type) {
                        ForEach(AccountKinds.all) { Text($0.label).tag($0.id) }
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
                        Button("Archivar cuenta", role: .destructive) { confirmDelete = true }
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
            .confirmationDialog("¿Archivar esta cuenta?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Archivar", role: .destructive, action: remove)
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Podrás verla en Archivadas.")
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
                errorMessage = "No se pudo archivar."
            }
        }
    }
}
#endif
