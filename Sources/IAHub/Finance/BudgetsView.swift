#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class BudgetsModel: ObservableObject {
    @Published var monthOffset = 0
    @Published private(set) var budgets: [Budget] = []
    @Published private(set) var loaded = false
    @Published var errorMessage: String?

    let today = Day.today()

    var month: Day { today.firstOfMonth(offset: monthOffset) }

    func load(client: FinanceClient) async {
        do {
            let result = try await client.budgets(year: month.year, month: month.month)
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
}

private struct BudgetsKey: Hashable {
    let offset: Int
    let revision: Int
}

struct BudgetsView: View {
    @ObservedObject var store: FinanceStore
    @StateObject private var model = BudgetsModel()
    let onClose: () -> Void

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FinanceHeader(title: "Presupuestos", onClose: onClose)
                    monthBar
                    if let message = model.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(FinanceStyle.expense)
                    }
                    if model.loaded && model.budgets.isEmpty && model.errorMessage == nil {
                        Text("No hay presupuestos para este mes. Créalos desde la versión web.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.top, 20)
                    }
                    ForEach(model.budgets, id: \.identity) { budget in
                        card(budget)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.load(client: store.client) }
        }
        .task(id: BudgetsKey(offset: model.monthOffset, revision: store.revision)) {
            await model.load(client: store.client)
        }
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

    private func card(_ budget: Budget) -> some View {
        let tint = budget.over ? FinanceStyle.expense : (budget.progress > 0.8 ? FinanceStyle.property : FinanceStyle.income)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(budget.title).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int((budget.progress * 100).rounded())) %")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            ProgressView(value: min(max(budget.progress, 0), 1)).tint(tint)
            HStack {
                Text("\(Money.format(budget.spent)) de \(Money.format(budget.amount))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(budget.over ? "Te has pasado" : "Quedan \(Money.format(budget.remaining))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(budget.over ? FinanceStyle.expense : Color.secondary)
            }
        }
        .padding(18)
        .glassCard(radius: 22)
    }
}
#endif
