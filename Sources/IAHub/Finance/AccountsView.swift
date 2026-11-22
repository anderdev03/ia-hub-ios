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

    @Environment(\.financeWide) private var wide
    @State private var showNew = false
    @State private var detail: Account?
    @State private var showArchived = false
    @State private var reordering = false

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
                    HStack {
                        Text("Tus cuentas por categoría").font(.footnote).foregroundStyle(Palette.textSecondary)
                        Spacer()
                        if !active.isEmpty {
                            SoftChip(title: reordering ? "Listo" : "Reordenar", systemImage: "arrow.up.arrow.down", selected: reordering) {
                                withAnimation(.easeInOut(duration: 0.25)) { reordering.toggle() }
                            }
                        }
                    }
                    if !store.referenceLoaded {
                        SkeletonCard(height: 190)
                        SkeletonCard(height: 120)
                    } else if active.isEmpty && store.accounts.isEmpty {
                        Text("Todavía no tienes cuentas. Añade la primera con el botón +.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .padding(.top, 20)
                    }
                    if wide {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 18, alignment: .top), GridItem(.flexible(), alignment: .top)],
                            alignment: .leading,
                            spacing: 18
                        ) {
                            ForEach(groups) { group in
                                groupView(title: group.title, accounts: group.accounts)
                            }
                        }
                    } else {
                        ForEach(groups) { group in
                            groupView(title: group.title, accounts: group.accounts)
                        }
                    }
                    if !archived.isEmpty {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { showArchived.toggle() } } label: {
                            HStack {
                                Text("Archivadas (\(archived.count))").font(.footnote.weight(.semibold))
                                Spacer()
                                Image(systemName: showArchived ? "chevron.up" : "chevron.down").font(.footnote.weight(.light))
                            }
                            .foregroundStyle(Palette.textSecondary)
                        }
                        .buttonStyle(.plain)
                        if showArchived { groupView(title: nil, accounts: archived) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .animation(.easeInOut(duration: 0.25), value: store.accounts.map(\.id))
                .pageColumn(web: FinanceLayout.webColumn)
            }
            .refreshable { await store.loadReference() }
        }
        .task {
            if !store.referenceLoaded {
                await store.loadReference()
                if !store.referenceLoaded {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    await store.loadReference()
                }
            }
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
                        HStack(spacing: 4) {
                            Button { detail = account } label: { row(account) }
                                .buttonStyle(.plain)
                                .disabled(reordering)
                            if reordering {
                                moveButton("chevron.up", enabled: index > 0) { move(account, in: accounts, by: -1) }
                                moveButton("chevron.down", enabled: index < accounts.count - 1) { move(account, in: accounts, by: 1) }
                            }
                        }
                        if index < accounts.count - 1 { Hairline().padding(.leading, 56) }
                    }
                }
                .padding(.horizontal, 14)
                .glassCard(radius: 22)
            }
        }
    }

    private func moveButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(enabled ? Palette.textSecondary : Palette.textTertiary.opacity(0.4))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func move(_ account: Account, in group: [Account], by delta: Int) {
        let ids = group.map(\.id)
        Task { await store.moveAccount(account.id, among: ids, by: delta) }
    }

    private func row(_ account: Account) -> some View {
        let tint = AccountTint.color(account)
        let note = accountNote(account)
        let entity = (account.entity ?? "").isEmpty ? "Sin entidad" : (account.entity ?? "")
        return HStack(spacing: 12) {
            Image(systemName: AccountKinds.icon(account.type))
                .font(.system(size: 14, weight: .light))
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
        SheetContainer(title: current.name, headless: true) {
            VStack(alignment: .leading, spacing: 16) {
                header
                SoftSegmented(options: [(key: 0, label: "Resumen"), (key: 1, label: "Historial")], selection: $tab)
                    .frame(maxWidth: 320)
                    .frame(maxWidth: .infinity)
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
        let tint = AccountTint.color(current)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: AccountKinds.icon(current.type))
                    .font(.system(size: 18, weight: .light))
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
                .subtleChartGrid(showY: !hidden)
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
    @State private var negative = false
    @State private var pickingType = false
    @State private var pickingColor = false
    @State private var colorHex: String?
    @State private var contentHeight: CGFloat = 520
    @FocusState private var focus: AccountField?

    private enum AccountField { case name, entity }

    init(store: FinanceStore, editing: Account? = nil) {
        self.store = store
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _type = State(initialValue: editing?.type ?? "bank")
        _entity = State(initialValue: editing?.entity ?? "")
        _archived = State(initialValue: editing?.isArchived ?? false)
        _colorHex = State(initialValue: editing?.color)
    }

    private var balance: Double? {
        if balanceText.isEmpty { return 0 }
        guard let value = Double(balanceText.replacingOccurrences(of: ",", with: ".")) else { return nil }
        return negative ? -value : value
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (editing != nil || balance != nil)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if editing == nil {
                    VStack(spacing: 2) {
                        AmountField(
                            text: $balanceText,
                            tint: negative ? FinanceStyle.expense : Palette.textPrimary,
                            negative: $negative
                        )
                        Text("Saldo inicial")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textTertiary)
                    }
                }

                VStack(spacing: 4) {
                    TextField(
                        "Nombre de la cuenta",
                        text: $name,
                        prompt: Text("Nombre de la cuenta").foregroundColor(Palette.textTertiary.opacity(0.7))
                    )
                    .font(.system(size: 16))
                    .multilineTextAlignment(.center)
                    .focused($focus, equals: .name)
                    .underlined(active: focus == .name)

                    TextField(
                        "Entidad (opcional)",
                        text: $entity,
                        prompt: Text("Entidad (opcional)").foregroundColor(Palette.textTertiary.opacity(0.7))
                    )
                    .font(.system(size: 16))
                    .multilineTextAlignment(.center)
                    .focused($focus, equals: .entity)
                    .underlined(active: focus == .entity)
                }

                VStack(spacing: 0) {
                    Hairline()
                    FieldRow(symbol: AccountKinds.icon(type)) {
                        PickerButton(placeholder: "Tipo", value: AccountKinds.label(type)) { pickingType = true }
                    }
                    Hairline()
                    FieldRow(symbol: "paintpalette") {
                        PickerButton(placeholder: "Color automático", value: colorHex == nil ? nil : "Color") { pickingColor = true }
                        if let swatch = Color(hexString: colorHex) {
                            Circle().fill(swatch).frame(width: 16, height: 16)
                        }
                    }
                    if editing != nil {
                        Hairline()
                        FieldRow(symbol: "archivebox") {
                            Text("Archivada")
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.textSecondary)
                            Spacer(minLength: 0)
                            SquareCheck(isOn: $archived)
                        }
                        .padding(.vertical, 13)
                    }
                }
                .padding(.horizontal, 12)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(FinanceStyle.expense)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 16) {
                    if editing != nil {
                        RoundButton(symbol: "archivebox", label: "Archivar cuenta", danger: true) { confirmDelete = true }
                    }
                    RoundButton(
                        symbol: "checkmark",
                        label: editing == nil ? "Crear cuenta" : "Guardar cambios",
                        disabled: !isValid,
                        saving: isSaving,
                        action: save
                    )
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
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(contentHeight + 8)])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .sheet(isPresented: $pickingType) {
            GridPickerSheet(
                sections: [
                    GridPickerSection(
                        id: "types",
                        title: nil,
                        items: AccountKinds.all.map { GridPickerItem(id: $0.id, label: $0.label, icon: .symbol(AccountKinds.icon($0.id))) }
                    ),
                ],
                selected: type
            ) { type = $0 }
        }
        .sheet(isPresented: $pickingColor) {
            ColorSheet(selected: colorHex) { colorHex = $0 }
        }
        .confirmationDialog("¿Archivar esta cuenta?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Archivar", role: .destructive, action: remove)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Podrás verla en Archivadas.")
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
                        changes: AccountChanges(
                            name: cleanName,
                            type: type,
                            entity: cleanEntity,
                            isArchived: archived,
                            color: colorHex == editing.color ? nil : (colorHex.map { ColorChange.set($0) } ?? .auto)
                        )
                    )
                } else {
                    try await store.client.createAccount(
                        NewAccount(name: cleanName, type: type, entity: cleanEntity.isEmpty ? nil : cleanEntity, color: colorHex, balance: balance ?? 0)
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
