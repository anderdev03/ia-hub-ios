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
                        HStack(spacing: 5) {
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            if item.estimated {
                                Text("≈")
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.textTertiary)
                                    .accessibilityLabel("Importe estimado")
                            }
                        }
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
        .padding(.vertical, item.estimated ? 12 : 8)
        .padding(.horizontal, item.estimated ? 14 : 0)
        .overlay {
            if item.estimated {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Palette.textTertiary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .padding(.vertical, item.estimated ? 4 : 0)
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
            Image(systemName: "checkmark.circle")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(FinanceStyle.income)
        } else {
            Button(action: onPay) {
                if paying {
                    ProgressView().frame(width: 22, height: 22)
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 20, weight: .light))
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
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption.weight(.light))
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
    @AppStorage("recurring-group-mode") private var groupModeRaw = "cadence"
    @AppStorage("finance.hidden") private var hidden = false
    @State private var showLater = false

    private var groupMode: RecurringGroupMode { RecurringGroupMode(rawValue: groupModeRaw) ?? .cadence }
    private var cardItems: [RecurringItem] { onlyPending ? summary.pending : summary.pending + summary.paid }

    private var isEmpty: Bool { summary.pending.isEmpty && summary.paid.isEmpty && summary.later.isEmpty }
    private var showsList: Bool {
        !cardItems.isEmpty || (!onlyPending && !summary.later.isEmpty)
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
                    ) { withAnimation(.easeInOut(duration: 0.3)) { onlyPending.toggle() } }
                    SoftChip(title: groupMode.label, systemImage: "square.3.layers.3d", selected: false) {
                        withAnimation(.easeInOut(duration: 0.3)) { groupModeRaw = groupMode.toggled.rawValue }
                    }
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
                VStack(alignment: .leading, spacing: 0) {
                    RecurringGroupedList(
                        items: cardItems,
                        mode: groupMode,
                        today: today,
                        payingId: payingId,
                        onOpen: onSelect,
                        onPay: onPay
                    )
                    if !onlyPending && !summary.later.isEmpty {
                        Hairline().padding(.top, 8)
                        DisclosureRow(title: showLater ? "Ocultar otros meses" : "Otros meses (\(summary.later.count))", expanded: showLater) {
                            showLater.toggle()
                        }
                        if showLater {
                            RecurringRowList(items: summary.later, today: today, payingId: payingId, onOpen: onSelect, onPay: onPay)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()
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
    @AppStorage("recurring-view") private var viewMode = "calendar"
    @AppStorage("recurring-group-mode") private var groupModeRaw = "cadence"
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
                    HStack {
                        Text("Suscripciones y pagos periódicos").font(.footnote).foregroundStyle(Palette.textSecondary)
                        Spacer()
                        SoftSegmented(
                            options: [(key: "calendar", label: "Calendario"), (key: "list", label: "Lista")],
                            selection: $viewMode
                        )
                        .frame(width: 210)
                    }
                    if viewMode == "calendar" {
                        RecurringCalendarView(store: store) { selected = $0 }
                    } else if let response = model.response {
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
                .pageColumn()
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
            Spacer()
            SoftChip(
                title: onlyPending ? "Pendientes" : "Todos",
                systemImage: "line.3.horizontal.decrease",
                selected: onlyPending
            ) { withAnimation(.easeInOut(duration: 0.3)) { onlyPending.toggle() } }
            SoftChip(title: (RecurringGroupMode(rawValue: groupModeRaw) ?? .cadence).label, systemImage: "square.3.layers.3d", selected: false) {
                withAnimation(.easeInOut(duration: 0.3)) { groupModeRaw = (RecurringGroupMode(rawValue: groupModeRaw) ?? .cadence).toggled.rawValue }
            }
        }
        if summary.hasTotals || summary.pendingExpense > 0 || summary.pendingIncome > 0 || summary.nextDue != nil {
            RecurringTotalsLine(summary: summary, today: today, hidden: hidden)
        }
        if response.items.isEmpty {
            Text("Sin movimientos recurrentes todavía.").font(.subheadline).foregroundStyle(Palette.textSecondary)
        }
        RecurringGroupedList(
            items: shown,
            mode: RecurringGroupMode(rawValue: groupModeRaw) ?? .cadence,
            today: today,
            payingId: payingId,
            onOpen: { selected = $0 },
            onPay: { pay($0) }
        )
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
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

private enum PayPicker: Int, Identifiable {
    case account
    case category
    case date
    case templateDate

    var id: Int { rawValue }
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
    @State private var picker: PayPicker?
    @State private var contentHeight: CGFloat = 520
    @FocusState private var noteFocused: Bool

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
        ScrollView {
            VStack(spacing: 18) {
                Button {
                    templateMode.toggle()
                    if templateMode { amountText = Money.editableText(item.amount) }
                } label: {
                    Text(templateMode ? "Volver al pago" : "Editar plantilla")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Palette.soft))
                }
                .buttonStyle(.plain)

                VStack(spacing: 2) {
                    AmountField(text: $amountText, tint: amountTint)
                    Text(caption)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                }

                TextField(
                    templateMode ? "Nombre" : "Concepto",
                    text: $note,
                    prompt: Text(templateMode ? "Nombre" : "Concepto").foregroundColor(Palette.textTertiary.opacity(0.7))
                )
                .font(.system(size: 16))
                .multilineTextAlignment(.center)
                .focused($noteFocused)
                .underlined(active: noteFocused)

                HStack(spacing: 6) {
                    ForEach(TransactionKind.recurringKinds) { kind in
                        ChipChoice(title: kind.label, active: type == kind.rawValue) { type = kind.rawValue }
                    }
                }
                .frame(maxWidth: 330)

                fields

                if let errorMessage {
                    Text(errorMessage)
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
        .onChange(of: type) { _ in
            if !categoryId.isEmpty, !store.categoryOptions(for: kind).contains(where: { $0.id == categoryId }) {
                categoryId = ""
            }
        }
        .task { propertyId = (try? await store.client.propertyOverview())?.property?.id }
        .sheet(item: $picker) { item in pickerSheet(item) }
        .confirmationDialog("¿Deshacer este pago?", isPresented: $confirmUndo, titleVisibility: .visible) {
            Button("Deshacer pago", role: .destructive, action: undoPayment)
            Button("Cancelar", role: .cancel) {}
        }
        .confirmationDialog("¿Eliminar esta plantilla?", isPresented: $confirmDeleteTemplate, titleVisibility: .visible) {
            Button("Eliminar plantilla", role: .destructive, action: deleteTemplate)
            Button("Cancelar", role: .cancel) {}
        }
    }

    private var amountTint: Color {
        switch kind {
        case .expense: return FinanceStyle.expense
        case .income: return FinanceStyle.income
        case .transfer, .adjustment: return Palette.textPrimary
        }
    }

    private var caption: String {
        if templateMode { return "Importe base" }
        if item.isPaid { return "Ajustar pago" }
        return item.categoryName.map { "Registrar pago · \($0)" } ?? "Registrar pago"
    }

    private var saveLabel: String {
        if templateMode { return "Guardar plantilla" }
        return item.isPaid ? "Guardar cambios" : "Marcar pagado"
    }

    private var accountName: String? {
        accountId.isEmpty ? nil : store.accounts.first { $0.id == accountId }?.name
    }

    private var categoryName: String? {
        categoryId.isEmpty ? nil : store.categoryName(categoryId)
    }

    private var showsCategory: Bool {
        store.categoryRequired(for: kind) || !store.categoryOptions(for: kind).isEmpty
    }

    private var fields: some View {
        VStack(spacing: 0) {
            Hairline()
            FieldRow(symbol: "wallet.pass") {
                PickerButton(placeholder: "Cuenta", value: accountName) { picker = .account }
            }
            if templateMode {
                if showsCategory {
                    Hairline()
                    FieldRow(symbol: "tag") {
                        PickerButton(placeholder: "Categoría", value: categoryName) { picker = .category }
                    }
                }
                Hairline()
                FieldRow(symbol: "calendar") {
                    PickerButton(placeholder: "Cobro", value: DayLabel.text(templateDay)) { picker = .templateDate }
                }
                Hairline()
                FieldRow(symbol: "repeat") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], spacing: 6) {
                        ForEach(Recurrence.all) { option in
                            ChipChoice(title: option.chip, active: recurrence == option.id) { recurrence = option.id }
                        }
                    }
                }
                .padding(.vertical, 10)
                Hairline()
                FieldRow(symbol: "plusminus") {
                    Text("Estimado (importe no fijo)")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer(minLength: 0)
                    SquareCheck(isOn: $estimated)
                }
                .padding(.vertical, 13)
                if propertyId != nil && type == "expense" {
                    Hairline()
                    FieldRow(symbol: "house") {
                        Picker("Piso", selection: $propertyPhase) {
                            Text("No es piso").tag("")
                            ForEach(PropertyPhases.all) { Text($0.label).tag($0.id) }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.textSecondary)
                        Spacer(minLength: 0)
                    }
                }
            } else {
                Hairline()
                FieldRow(symbol: "calendar") { dateChips }
                    .padding(.vertical, 8)
            }
        }
        .padding(.horizontal, 12)
    }

    private var dateChips: some View {
        let today = Day.today()
        let options: [(String, Day)] = [
            ("Hoy", today),
            ("Ayer", today.adding(days: -1)),
            ("Hace 2 días", today.adding(days: -2)),
        ]
        let custom = !options.contains { $0.1 == day }
        return HStack(spacing: 6) {
            ForEach(options.indices, id: \.self) { index in
                ChipChoice(title: options[index].0, active: day == options[index].1) { day = options[index].1 }
            }
            Button { picker = .date } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(custom ? Palette.onAccentFill : Palette.textSecondary)
                    .frame(width: 34, height: 30)
                    .background(Capsule().fill(custom ? Palette.accentFill : Palette.soft))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Elegir fecha")
        }
    }

    private var actions: some View {
        HStack(spacing: 16) {
            if templateMode {
                RoundButton(symbol: "trash", label: "Eliminar plantilla", danger: true) { confirmDeleteTemplate = true }
            } else if item.isPaid {
                RoundButton(symbol: "arrow.uturn.backward", label: "Deshacer pago", danger: true) { confirmUndo = true }
            }
            RoundButton(
                symbol: "checkmark",
                label: saveLabel,
                disabled: accountId.isEmpty || !amountValid || (templateMode && !categoryOk),
                saving: isWorking
            ) {
                if templateMode { saveTemplate() } else { savePayment() }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func pickerSheet(_ item: PayPicker) -> some View {
        switch item {
        case .account:
            GridPickerSheet(
                sections: PickerSections.accounts(store.activeAccounts),
                selected: accountId
            ) { accountId = $0 }
        case .category:
            GridPickerSheet(
                sections: PickerSections.categories(
                    store.categoryTree,
                    kind: kind,
                    required: store.categoryRequired(for: kind)
                ),
                selected: categoryId,
                compact: true
            ) { categoryId = $0 }
        case .date:
            DateSheet(day: $day)
        case .templateDate:
            DateSheet(day: $templateDay)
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
