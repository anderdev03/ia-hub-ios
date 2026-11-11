#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class PropertyModel: ObservableObject {
    @Published private(set) var overview: PropertyOverview?
    @Published var errorMessage: String?

    func load(client: FinanceClient) async {
        do {
            let result = try await client.propertyOverview()
            if Task.isCancelled { return }
            overview = result
            errorMessage = nil
        } catch let error as FinanceError {
            if Task.isCancelled { return }
            errorMessage = error.errorDescription
        } catch {
            if Task.isCancelled { return }
            errorMessage = "No se pudo cargar el patrimonio."
        }
    }

    func setExcluded(client: FinanceClient, id: String, excluded: Bool) async {
        do {
            try await client.setPaymentExcluded(id: id, excluded: excluded)
            await load(client: client)
        } catch let error as FinanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "No se pudo actualizar el pago."
        }
    }
}

struct StackedBar: View {
    let segments: [(value: Double, color: Color)]

    var body: some View {
        GeometryReader { proxy in
            let total = max(segments.reduce(0) { $0 + max($1.value, 0) }, 0.0001)
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    Rectangle()
                        .fill(segment.color)
                        .frame(width: proxy.size.width * max(segment.value, 0) / total)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 8)
        .background(Capsule().fill(Palette.soft))
        .clipShape(Capsule())
    }
}

struct PropertyView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model = PropertyModel()
    @AppStorage("finance.hidden") private var hidden = false
    @State private var showEdit = false
    @State private var showPayment = false

    private func money(_ value: Double) -> String { Money.format(value, hidden: hidden) }

    var body: some View {
        SheetContainer(title: "Patrimonio", headless: true) {
            VStack(alignment: .leading, spacing: 18) {
                ErrorLine(message: model.errorMessage)
                if let overview = model.overview {
                    totalsCard(overview)
                    houseCard(overview)
                    if !overview.sections.isEmpty { sectionsCard(overview) }
                    paymentsCard(overview)
                } else if model.errorMessage == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
        }
        .task(id: store.revision) { await model.load(client: store.client) }
        .sheet(isPresented: $showEdit) {
            PropertyEditSheet(store: store, property: model.overview?.property) {
                Task { await model.load(client: store.client) }
            }
        }
        .sheet(isPresented: $showPayment) {
            PropertyPaymentSheet(store: store, propertyId: model.overview?.property?.id ?? "") {
                Task { await model.load(client: store.client) }
            }
        }
    }

    private func totalsCard(_ overview: PropertyOverview) -> some View {
        let base = Patrimony(accounts: store.accounts, property: nil)
        let paid = overview.totals.paid
        let total = base.liquid + base.investment + paid
        func pct(_ value: Double) -> String { total > 0 ? String(format: "%.0f%%", value / total * 100) : "0%" }
        return VStack(alignment: .leading, spacing: 14) {
            CaptionLabel(text: "Patrimonio total")
            Text(money(total))
                .font(.system(size: 34, weight: .bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            StackedBar(segments: [
                (value: max(base.liquid, 0), color: FinanceStyle.liquid),
                (value: max(base.investment, 0), color: FinanceStyle.investment),
                (value: max(paid, 0), color: FinanceStyle.property),
            ])
            HStack(alignment: .top, spacing: 10) {
                cell("Líquido", money(base.liquid), pct(base.liquid) + " del patrimonio", FinanceStyle.liquid)
                cell("Inversión", money(base.investment), pct(base.investment) + " del patrimonio", FinanceStyle.investment)
                cell(
                    "Casa",
                    money(paid),
                    overview.target.map { "de " + money($0) } ?? "Aportado a la casa",
                    FinanceStyle.property
                )
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func cell(_ title: String, _ value: String, _ caption: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(caption).font(.system(size: 10)).foregroundStyle(Palette.textSecondary).lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.soft))
    }

    private func houseCard(_ overview: PropertyOverview) -> some View {
        let property = overview.property
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                CaptionLabel(text: "Casa")
                Spacer()
                SoftChip(title: property == nil ? "Configurar piso" : "Editar", systemImage: "pencil") { showEdit = true }
                if property != nil {
                    SoftChip(title: "Añadir pago", systemImage: "plus") { showPayment = true }
                }
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(property?.name ?? "Mi piso").font(.headline)
                    Text(property == nil ? "Aún no has configurado el piso" : "Aportado hasta hoy")
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                if let target = overview.target {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Objetivo").font(.caption2).foregroundStyle(Palette.textSecondary)
                        Text(money(target)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                }
            }
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(money(overview.totals.paid)).font(.system(size: 24, weight: .semibold))
                    Text("Histórico + pagos vinculados").font(.caption2).foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                if let remaining = overview.totals.remaining {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Quedan " + money(remaining)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        if let progress = overview.totals.progress {
                            Text("\(BudgetRules.percent(progress))% del objetivo").font(.caption2).foregroundStyle(Palette.textSecondary)
                        }
                    }
                }
            }
            if let progress = overview.totals.progress {
                ProgressBar(value: progress, tint: FinanceStyle.property)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func sectionsCard(_ overview: PropertyOverview) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(overview.sections.enumerated()), id: \.element.id) { index, section in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(section.label).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                        Spacer()
                        Text(money(section.paid)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    ForEach(section.items) { item in
                        HStack {
                            Text(item.label).lineLimit(1)
                            Spacer()
                            Text(money(item.amount)).monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                    }
                    if let target = section.target {
                        HStack {
                            Spacer()
                            if let remaining = section.remaining, remaining > 0 {
                                Text("Faltan \(money(remaining)) de \(money(target))")
                            } else {
                                Text("Objetivo " + money(target))
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                    }
                }
                .padding(.vertical, 12)
                if index < overview.sections.count - 1 { Hairline() }
            }
        }
        .padding(.horizontal, 18)
        .glassCard()
    }

    private func paymentsCard(_ overview: PropertyOverview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CaptionLabel(text: "Pagos vinculados")
                Spacer()
                Text("\(overview.payments.count) \(overview.payments.count == 1 ? "pago" : "pagos")")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            if overview.payments.contains(where: { $0.excluded }) {
                Text("Los pagos en «No suma» no cuentan en los totales. Toca el botón de un pago para que sume.")
                    .font(.caption2)
                    .foregroundStyle(Palette.textSecondary)
            }
            if overview.payments.isEmpty {
                VStack(spacing: 4) {
                    Text("Todavía no hay pagos vinculados al piso.").font(.subheadline)
                    Text("Marca una letra recurrente como Piso o añade un pago manual.")
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            VStack(spacing: 0) {
                ForEach(Array(overview.payments.enumerated()), id: \.element.id) { index, payment in
                    paymentRow(payment)
                    if index < overview.payments.count - 1 { Hairline() }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func paymentRow(_ payment: PropertyPayment) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(payment.note ?? "Pago del piso").font(.subheadline.weight(.medium)).lineLimit(1)
                Text(paymentSubtitle(payment)).font(.caption2).foregroundStyle(Palette.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            SoftChip(
                title: payment.excluded ? "No suma" : "Suma",
                systemImage: payment.excluded ? "nosign" : "checkmark",
                selected: !payment.excluded
            ) {
                Task { await model.setExcluded(client: store.client, id: payment.id, excluded: !payment.excluded) }
            }
            Text(money(payment.amount))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .opacity(payment.excluded ? 0.5 : 1)
        }
        .padding(.vertical, 10)
    }

    private func paymentSubtitle(_ payment: PropertyPayment) -> String {
        var parts: [String] = []
        if let day = Day(key: payment.date) {
            parts.append("\(day.day) \(Day.shortMonthNames[day.month - 1]) \(day.year)")
        }
        if let account = payment.accountName, !account.isEmpty { parts.append(account) }
        parts.append(PropertyPhases.label(payment.propertyPhase))
        return parts.joined(separator: " · ")
    }
}

struct PropertyEditSheet: View {
    @ObservedObject var store: FinanceStore
    let property: PropertyInfo?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var targetText: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: FinanceStore, property: PropertyInfo?, onSaved: @escaping () -> Void) {
        self.store = store
        self.property = property
        self.onSaved = onSaved
        _name = State(initialValue: property?.name ?? "")
        _targetText = State(initialValue: property?.targetPrice.map { Money.editableText($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Objetivo total", text: $targetText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 28, weight: .bold))
                } header: {
                    Text("Objetivo total · compra, mejoras y mobiliario")
                }
                Section {
                    TextField("Nombre (Piso)", text: $name)
                } footer: {
                    Text("Los pagos históricos no se descuentan de tus cuentas.")
                }
                if let errorMessage {
                    Section { Text(errorMessage).font(.footnote).foregroundStyle(FinanceStyle.expense) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .navigationTitle("Configurar piso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        if isSaving { ProgressView() } else { Text("Guardar").fontWeight(.semibold) }
                    }
                    .disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let update = PropertyUpdate(
            name: trimmed.isEmpty ? "Piso" : trimmed,
            targetPrice: targetText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Money.parse(targetText)
        )
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.client.updateProperty(update)
                store.didMutate()
                onSaved()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo guardar."
            }
        }
    }
}

struct PropertyPaymentSheet: View {
    @ObservedObject var store: FinanceStore
    let propertyId: String
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var note = ""
    @State private var phase = "down_payment"
    @State private var accountId = ""
    @State private var categoryId = ""
    @State private var day = Day.today()
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var canSave: Bool {
        Money.parse(amountText) != nil && !accountId.isEmpty && !categoryId.isEmpty && !propertyId.isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("0,00", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 28, weight: .bold))
                } header: {
                    Text("Pago del piso · resta de la cuenta y suma al piso")
                }
                Section {
                    TextField("Concepto (Pago del piso)", text: $note)
                    Picker("Fase", selection: $phase) {
                        ForEach(PropertyPhases.all) { Text($0.label).tag($0.id) }
                    }
                    Picker("Cuenta", selection: $accountId) {
                        if accountId.isEmpty { Text("Elegir").tag("") }
                        ForEach(store.activeAccounts) { Text($0.name).tag($0.id) }
                    }
                    Picker("Categoría", selection: $categoryId) {
                        if categoryId.isEmpty { Text("Elegir").tag("") }
                        ForEach(store.categoryOptions(for: .expense)) { Text(store.categoryLabel($0)).tag($0.id) }
                    }
                    DatePicker("Fecha", selection: $day.asDate, displayedComponents: .date)
                }
                if let errorMessage {
                    Section { Text(errorMessage).font(.footnote).foregroundStyle(FinanceStyle.expense) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .navigationTitle("Añadir pago del piso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        if isSaving { ProgressView() } else { Text("Añadir").fontWeight(.semibold) }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        guard let amount = Money.parse(amountText) else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = NewTransaction(
            accountId: accountId,
            type: "expense",
            amount: amount,
            date: day.key,
            categoryId: categoryId,
            note: trimmed.isEmpty ? "Pago del piso" : trimmed,
            propertyId: propertyId,
            propertyPhase: phase
        )
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.client.createTransaction(new)
                store.didMutate()
                onSaved()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo guardar."
            }
        }
    }
}
#endif
