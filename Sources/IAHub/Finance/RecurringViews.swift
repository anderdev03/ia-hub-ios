#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

enum DueStyle {
    static func color(_ tone: DueTone) -> Color {
        switch tone {
        case .paid: return FinanceStyle.income
        case .today, .soon: return FinanceStyle.liquid
        case .overdue: return FinanceStyle.expense
        case .upcoming: return Palette.textSecondary
        }
    }
}

struct RecurringRow: View {
    let item: RecurringItem
    let today: Day
    let paying: Bool
    let onOpen: () -> Void
    let onPay: () -> Void
    @AppStorage("finance.hidden") private var hidden = false

    private var due: DueInfo { RecurringDue.info(item, today: today) }
    private var tint: Color { item.isIncome ? FinanceStyle.income : FinanceStyle.expense }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    Circle().fill(tint).frame(width: 8, height: 8).opacity(item.isPaid ? 0.45 : 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .opacity(item.isPaid ? 0.6 : 1)
                        subtitle.font(.caption).foregroundColor(Palette.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text((item.isIncome ? "+" : "−") + Money.format(item.shownAmount, hidden: hidden))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                        .opacity(item.isPaid ? 0.6 : 1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing
        }
        .padding(.vertical, 8)
    }

    private var subtitle: Text {
        var base = "\(Recurrence.option(item.recurrence).short) · día \(item.day)"
        if let account = item.accountName, !account.isEmpty { base += " · \(account)" }
        if !item.isPaid, !due.label.isEmpty {
            return Text(base + " · ") + Text(due.label).foregroundColor(DueStyle.color(due.tone))
        }
        return Text(base)
    }

    @ViewBuilder
    private var trailing: some View {
        if item.isPaid {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(FinanceStyle.income)
        } else {
            Button(action: onPay) {
                if paying {
                    ProgressView().frame(width: 22, height: 22)
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .buttonStyle(.plain)
            .disabled(paying)
            .accessibilityLabel("Marcar como pagado")
        }
    }
}

struct RecurringRowList: View {
    let items: [RecurringItem]
    let today: Day
    let payingId: String?
    let onOpen: (RecurringItem) -> Void
    let onPay: (RecurringItem) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                RecurringRow(
                    item: item,
                    today: today,
                    paying: payingId == item.id,
                    onOpen: { onOpen(item) },
                    onPay: { onPay(item) }
                )
                if index < items.count - 1 { Hairline() }
            }
        }
    }
}

struct DisclosureRow: View {
    let title: String
    let expanded: Bool
    let action: () -> Void

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: {
            HStack {
                Text(title).font(.caption.weight(.medium))
                Spacer()
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption)
            }
            .foregroundStyle(Palette.textSecondary)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct RecurringTotalsLine: View {
    let summary: RecurringSummary
    let today: Day
    let hidden: Bool

    private func money(_ value: Double, sign: String) -> Text {
        Text(sign + Money.format(value, hidden: hidden)).bold()
    }

    private var text: Text {
        var parts: [Text] = []
        if summary.hasTotals {
            parts.append(Text("Fijos ").foregroundColor(Palette.textSecondary))
            if summary.totalExpense > 0 {
                parts.append(money(summary.totalExpense, sign: "−").foregroundColor(FinanceStyle.expense))
                parts.append(Text("  "))
            }
            if summary.totalIncome > 0 {
                parts.append(money(summary.totalIncome, sign: "+").foregroundColor(FinanceStyle.income))
                parts.append(Text("  "))
            }
        }
        if summary.pendingExpense > 0 {
            parts.append(Text("Pendiente ").foregroundColor(Palette.textSecondary))
            parts.append(money(summary.pendingExpense, sign: "−").foregroundColor(FinanceStyle.expense))
            parts.append(Text("  "))
        }
        if summary.pendingIncome > 0 {
            parts.append(Text("Por cobrar ").foregroundColor(Palette.textSecondary))
            parts.append(money(summary.pendingIncome, sign: "+").foregroundColor(FinanceStyle.income))
            parts.append(Text("  "))
        }
        let next = RecurringDue.nextLabel(summary.nextDue, today: today)
        if !next.isEmpty {
            parts.append(Text("Próximo ").foregroundColor(Palette.textSecondary))
            parts.append(Text(next).bold())
        }
        return parts.reduce(Text("")) { $0 + $1 }
    }

    var body: some View {
        text.font(.caption2).monospacedDigit()
    }
}

struct RecurringCard: View {
    let summary: RecurringSummary
    let today: Day
    let payingId: String?
    let onOpenAll: () -> Void
    let onSelect: (RecurringItem) -> Void
    let onPay: (RecurringItem) -> Void

    @AppStorage("recurring-only-pending") private var onlyPending = false
    @AppStorage("finance.hidden") private var hidden = false
    @State private var showPaid = false
    @State private var showLater = false

    private let maxPending = 5

    private var isEmpty: Bool { summary.pending.isEmpty && summary.paid.isEmpty && summary.later.isEmpty }
    private var visiblePending: [RecurringItem] { Array(summary.pending.prefix(maxPending)) }
    private var hiddenPending: Int { summary.pending.count - visiblePending.count }

    private var showsList: Bool {
        !visiblePending.isEmpty || (!onlyPending && (!summary.paid.isEmpty || !summary.later.isEmpty))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: onOpenAll) {
                    CaptionLabel(text: "Recurrentes")
                }
                .buttonStyle(.plain)
                Spacer()
                if !isEmpty {
                    Text(summary.pending.isEmpty ? "Todo pagado" : "\(summary.pending.count) pendiente\(summary.pending.count == 1 ? "" : "s")")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(summary.pending.isEmpty ? FinanceStyle.income : Palette.textSecondary)
                    SoftChip(
                        title: onlyPending ? "Pendientes" : "Todos",
                        systemImage: "line.3.horizontal.decrease",
                        selected: onlyPending
                    ) { onlyPending.toggle() }
                }
            }
            .padding(.horizontal, 4)

            if isEmpty {
                Text("Sin movimientos recurrentes todavía.")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 4)
            } else if summary.hasTotals || summary.pendingExpense > 0 || summary.pendingIncome > 0 || summary.nextDue != nil {
                RecurringTotalsLine(summary: summary, today: today, hidden: hidden)
                    .padding(.horizontal, 4)
            }

            if showsList {
                VStack(spacing: 0) {
                    RecurringRowList(items: visiblePending, today: today, payingId: payingId, onOpen: onSelect, onPay: onPay)
                    if !onlyPending && !summary.paid.isEmpty {
                        if !visiblePending.isEmpty { Hairline() }
                        DisclosureRow(title: showPaid ? "Ocultar pagados" : "Pagados (\(summary.paid.count))", expanded: showPaid) {
                            showPaid.toggle()
                        }
                        if showPaid {
                            RecurringRowList(items: summary.paid, today: today, payingId: payingId, onOpen: onSelect, onPay: onPay)
                        }
                    }
                    if !onlyPending && !summary.later.isEmpty {
                        Hairline()
                        DisclosureRow(title: showLater ? "Ocultar otros meses" : "Otros meses (\(summary.later.count))", expanded: showLater) {
                            showLater.toggle()
                        }
                        if showLater {
                            RecurringRowList(items: summary.later, today: today, payingId: payingId, onOpen: onSelect, onPay: onPay)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .glassCard(radius: 26)
            }

            if hiddenPending > 0 {
                Button(action: onOpenAll) {
                    Text("Ver todos los recurrentes (\(summary.pending.count))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FinanceStyle.liquid)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 4)
            }
        }
    }
}

@MainActor
final class RecurringModel: ObservableObject {
    @Published private(set) var response: RecurringResponse?
    @Published var errorMessage: String?

    func load(client: FinanceClient) async {
        do {
            let result = try await client.recurring()
            if Task.isCancelled { return }
            response = result
            errorMessage = nil
        } catch let error as FinanceError {
            if Task.isCancelled { return }
            errorMessage = error.errorDescription
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudieron cargar los recurrentes."
        }
    }
}

struct RecurringView: View {
    @ObservedObject var store: FinanceStore
    let onClose: () -> Void

    @StateObject private var model = RecurringModel()
    @AppStorage("recurring-only-pending") private var onlyPending = false
    @AppStorage("finance.hidden") private var hidden = false
    @State private var selected: RecurringItem?
    @State private var payingId: String?
    @State private var actionError: String?

    private let today = Day.today()

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Recurrentes", onClose: onClose)
                    if let response = model.response {
                        content(response)
                    } else if let message = model.errorMessage {
                        Text(message).font(.subheadline).foregroundStyle(FinanceStyle.expense)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                    }
                    ErrorLine(message: actionError)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.load(client: store.client) }
        }
        .task(id: store.revision) { await model.load(client: store.client) }
        .sheet(item: $selected) { item in RecurringPaymentSheet(store: store, item: item) }
    }

    @ViewBuilder
    private func content(_ response: RecurringResponse) -> some View {
        let summary = RecurringSummary(items: response.items, month: response.month, today: today)
        let shown = onlyPending ? response.items.filter { !$0.isPaid } : response.items
        HStack {
            Text("Suscripciones y pagos periódicos").font(.footnote).foregroundStyle(Palette.textSecondary)
            Spacer()
            SoftChip(
                title: onlyPending ? "Pendientes" : "Todos",
                systemImage: "line.3.horizontal.decrease",
                selected: onlyPending
            ) { onlyPending.toggle() }
        }
        if summary.hasTotals || summary.pendingExpense > 0 || summary.pendingIncome > 0 || summary.nextDue != nil {
            RecurringTotalsLine(summary: summary, today: today, hidden: hidden)
        }
        if response.items.isEmpty {
            Text("Sin movimientos recurrentes todavía.").font(.subheadline).foregroundStyle(Palette.textSecondary)
        }
        ForEach(RecurringGrouping.byCadence(shown)) { group in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(group.title).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text("\(group.items.count)").font(.caption).foregroundStyle(Palette.textSecondary)
                }
                RecurringRowList(items: group.items, today: today, payingId: payingId, onOpen: { selected = $0 }, onPay: { pay($0) })
                    .padding(.horizontal, 14)
                    .glassCard(radius: 22)
            }
        }
    }

    private func pay(_ item: RecurringItem) {
        guard payingId == nil else { return }
        payingId = item.id
        actionError = nil
        Task {
            defer { payingId = nil }
            do {
                try await store.client.registerPayment(.quick(item: item, today: Day.today()))
                store.didMutate()
            } catch let error as FinanceError {
                actionError = error.errorDescription
            } catch {
                actionError = "No se pudo registrar el pago."
            }
        }
    }
}

struct RecurringPaymentSheet: View {
    @ObservedObject var store: FinanceStore
    let item: RecurringItem

    @Environment(\.dismiss) private var dismiss
    @State private var templateMode = false
    @State private var type: String
    @State private var accountId: String
    @State private var amountText: String
    @State private var day: Day
    @State private var note: String
    @State private var recurrence: String
    @State private var estimated: Bool
    @State private var categoryId: String
    @State private var propertyPhase: String
    @State private var templateDay: Day
    @State private var propertyId: String?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var confirmUndo = false
    @State private var confirmDeleteTemplate = false

    init(store: FinanceStore, item: RecurringItem) {
        self.store = store
        self.item = item
        let payment = item.payment
        let due = Day(key: item.dueDate) ?? Day.today()
        _type = State(initialValue: item.type)
        _accountId = State(initialValue: payment?.accountId ?? item.accountId)
        _amountText = State(initialValue: Money.editableText(payment?.amount ?? item.amount))
        _day = State(initialValue: payment.flatMap { Day(key: $0.date) } ?? Day.today())
        _note = State(initialValue: payment?.note ?? item.note ?? "")
        _recurrence = State(initialValue: item.recurrence)
        _estimated = State(initialValue: item.estimated)
        _categoryId = State(initialValue: item.categoryId ?? "")
        _propertyPhase = State(initialValue: item.propertyId == nil ? "" : (item.propertyPhase ?? "other"))
        _templateDay = State(initialValue: due)
    }

    private var kind: TransactionKind { TransactionKind(rawValue: type) ?? .expense }
    private var amountValid: Bool { Money.parse(amountText) != nil }
    private var categoryOk: Bool { !store.categoryRequired(for: kind) || !categoryId.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(templateMode ? "← Volver al pago" : "Editar plantilla") {
                        templateMode.toggle()
                        if templateMode { amountText = Money.editableText(item.amount) }
                    }
                }
                if templateMode { templateForm } else { paymentForm }
                if let errorMessage {
                    Section { Text(errorMessage).font(.footnote).foregroundStyle(FinanceStyle.expense) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .navigationTitle(templateMode ? "Editar plantilla" : (item.isPaid ? "Ajustar pago" : "Registrar pago"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: templateMode ? saveTemplate : savePayment) {
                        if isWorking { ProgressView() } else { Text(saveLabel).fontWeight(.semibold) }
                    }
                    .disabled(isWorking || accountId.isEmpty || !amountValid || (templateMode && !categoryOk))
                }
            }
            .task { propertyId = (try? await store.client.propertyOverview())?.property?.id }
            .confirmationDialog("¿Deshacer este pago?", isPresented: $confirmUndo, titleVisibility: .visible) {
                Button("Deshacer pago", role: .destructive, action: undoPayment)
                Button("Cancelar", role: .cancel) {}
            }
            .confirmationDialog("¿Eliminar esta plantilla?", isPresented: $confirmDeleteTemplate, titleVisibility: .visible) {
                Button("Eliminar plantilla", role: .destructive, action: deleteTemplate)
                Button("Cancelar", role: .cancel) {}
            }
        }
    }

    private var saveLabel: String {
        if templateMode { return "Guardar" }
        return item.isPaid ? "Guardar" : "Marcar pagado"
    }

    @ViewBuilder
    private var paymentForm: some View {
        Section {
            Picker("Tipo", selection: $type) {
                ForEach(TransactionKind.recurringKinds) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
        }
        Section {
            TextField("0,00", text: $amountText)
                .keyboardType(.decimalPad)
                .font(.system(size: 28, weight: .bold))
        } header: {
            Text(item.isPaid ? "Ajustar pago" : (item.categoryName.map { "Registrar pago · \($0)" } ?? "Registrar pago"))
        }
        Section {
            TextField("Concepto", text: $note)
            Picker("Cuenta", selection: $accountId) {
                ForEach(store.activeAccounts) { Text($0.name).tag($0.id) }
            }
            DatePicker("Fecha", selection: $day.asDate, displayedComponents: .date)
        }
        if item.isPaid {
            Section {
                Button("Deshacer pago", role: .destructive) { confirmUndo = true }
            }
        }
    }

    @ViewBuilder
    private var templateForm: some View {
        Section {
            Picker("Tipo", selection: $type) {
                ForEach(TransactionKind.recurringKinds) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
        }
        Section {
            TextField("0,00", text: $amountText)
                .keyboardType(.decimalPad)
                .font(.system(size: 28, weight: .bold))
        } header: {
            Text("Importe base")
        }
        Section {
            TextField("Nombre", text: $note)
            Picker("Se repite", selection: $recurrence) {
                ForEach(Recurrence.all) { Text($0.chip).tag($0.id) }
            }
            Picker("Cuenta", selection: $accountId) {
                ForEach(store.activeAccounts) { Text($0.name).tag($0.id) }
            }
            if store.categoryRequired(for: kind) || !store.categoryOptions(for: kind).isEmpty {
                Picker("Categoría", selection: $categoryId) {
                    if categoryId.isEmpty { Text("Elegir").tag("") }
                    ForEach(store.categoryOptions(for: kind)) { Text(store.categoryLabel($0)).tag($0.id) }
                }
            }
            DatePicker("Cobro", selection: $templateDay.asDate, displayedComponents: .date)
            Toggle("Estimado (importe no fijo)", isOn: $estimated)
        }
        if propertyId != nil && type == "expense" {
            Section("Piso") {
                Picker("Piso", selection: $propertyPhase) {
                    Text("No es piso").tag("")
                    ForEach(PropertyPhases.all) { Text($0.label).tag($0.id) }
                }
            }
        }
        Section {
            Button("Eliminar plantilla", role: .destructive) { confirmDeleteTemplate = true }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        isWorking = true
        errorMessage = nil
        Task {
            defer { isWorking = false }
            do {
                try await work()
                store.didMutate()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo guardar."
            }
        }
    }

    private func savePayment() {
        guard let amount = Money.parse(amountText) else { return }
        let client = store.client
        let item = item
        let type = type
        let accountId = accountId
        let dayKey = day.key
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteText = note
        run {
            if let payment = item.payment {
                try await client.adjustPayment(
                    id: payment.id,
                    PaymentAdjustment(type: type, accountId: accountId, amount: amount, date: dayKey, note: trimmed.isEmpty ? nil : trimmed)
                )
            } else {
                try await client.registerPayment(
                    RecurringPaymentRequest(item: item, type: type, accountId: accountId, amount: amount, date: dayKey, note: noteText)
                )
            }
        }
    }

    private func saveTemplate() {
        guard let amount = Money.parse(amountText) else { return }
        let client = store.client
        let id = item.id
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? item.categoryName : trimmed
        let linkProperty = !propertyPhase.isEmpty && propertyId != nil
        let changes = RecurringTemplateChanges(
            type: type,
            accountId: accountId,
            amount: amount,
            note: name,
            date: templateDay.key != String(item.dueDate.prefix(10)) ? templateDay.key : nil,
            recurrence: recurrence,
            estimated: estimated,
            categoryId: categoryId.isEmpty ? nil : categoryId,
            propertyId: linkProperty ? propertyId : nil,
            propertyPhase: linkProperty ? propertyPhase : nil
        )
        run { try await client.updateRecurringTemplate(id: id, changes) }
    }

    private func undoPayment() {
        guard let payment = item.payment else { return }
        let client = store.client
        let id = payment.id
        run { try await client.deleteTransaction(id: id) }
    }

    private func deleteTemplate() {
        let client = store.client
        let id = item.id
        run { try await client.deleteTransaction(id: id) }
    }
}
#endif
