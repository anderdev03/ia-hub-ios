#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class FinanceStore: ObservableObject {
    let client: FinanceClient
    @Published private(set) var accounts: [Account] = []
    @Published private(set) var categories: [FinanceCategory] = []
    @Published private(set) var categoryTree: [FinanceCategory] = []
    @Published private(set) var revision = 0
    @Published var homeRange: HomeRange = .month
    @Published var homeLoading = false
    @Published private(set) var referenceLoaded = false
    @Published var historyRequest: HistoryFilters?

    init(client: FinanceClient) {
        self.client = client
    }

    var activeAccounts: [Account] { accounts.filter { !$0.isArchived } }

    func openHistory(_ movements: CashflowMovements) {
        historyRequest = movements.historyFilters
    }

    func primeFromCache() async {
        guard !referenceLoaded else { return }
        let replay = FinanceClient(transport: ReplayTransport(store: DiskResponseStore.shared))
        async let cachedAccounts = try? replay.accounts()
        async let cachedTree = try? replay.categoryTree()
        guard let cached = await cachedAccounts, !referenceLoaded else { return }
        accounts = cached.sorted { $0.order < $1.order }
        referenceLoaded = true
        if let tree = await cachedTree, categoryTree.isEmpty {
            categoryTree = tree
            categories = FinanceCategory.flatten(tree)
        }
    }

    func loadReference() async {
        async let a = try? client.accounts()
        async let t = try? client.categoryTree()
        if let accounts = await a {
            self.accounts = accounts.sorted { $0.order < $1.order }
            referenceLoaded = true
        }
        if let tree = await t {
            categoryTree = tree
            categories = FinanceCategory.flatten(tree)
        }
    }

    func moveAccount(_ id: String, among ids: [String], by delta: Int) async {
        guard let from = ids.firstIndex(of: id) else { return }
        let to = from + delta
        guard ids.indices.contains(to) else { return }
        var ordered = ids
        ordered.swapAt(from, to)
        var slots = ids.compactMap { gid in accounts.first { $0.id == gid }?.order }.sorted()
        if slots.count != ordered.count || Set(slots).count != slots.count { slots = Array(0..<ordered.count) }
        let items = zip(ordered, slots).map { OrderItem(id: $0, order: $1) }
        let order = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.order) })
        accounts = accounts
            .map { account in
                guard let value = order[account.id] else { return account }
                return Account(
                    id: account.id,
                    name: account.name,
                    type: account.type,
                    entity: account.entity,
                    currency: account.currency,
                    color: account.color,
                    balance: account.balance,
                    isArchived: account.isArchived,
                    order: value
                )
            }
            .sorted { $0.order < $1.order }
        Haptics.selection()
        do {
            try await client.reorderAccounts(items)
        } catch {
            await loadReference()
        }
    }

    func moveCategory(_ id: String, among ids: [String], by delta: Int) async {
        guard let from = ids.firstIndex(of: id) else { return }
        let to = from + delta
        guard ids.indices.contains(to) else { return }
        var ordered = ids
        ordered.swapAt(from, to)
        Haptics.selection()
        try? await client.reorderCategories(ordered.enumerated().map { OrderItem(id: $1, order: $0) })
        await loadReference()
    }

    func didMutate() {
        Haptics.success()
        revision += 1
        Task { await loadReference() }
    }

    func accountName(_ id: String) -> String {
        accounts.first { $0.id == id }?.name ?? "Cuenta"
    }

    func categoryName(_ id: String?) -> String? {
        guard let id else { return nil }
        return categories.first { $0.id == id }?.name
    }

    func categoryLabel(_ category: FinanceCategory) -> String {
        if let pid = category.parentCategoryId, let parent = categories.first(where: { $0.id == pid }) {
            return "\(parent.name) › \(category.name)"
        }
        return category.name
    }

    func categoryOptions(for kind: TransactionKind) -> [FinanceCategory] {
        categories.filter { $0.children.isEmpty && ($0.type ?? "expense") == kind.rawValue }
    }

    func categoryRequired(for kind: TransactionKind) -> Bool {
        kind != .transfer || !categoryOptions(for: .transfer).isEmpty
    }
}

struct AccountKind: Identifiable {
    let id: String
    let label: String
}

enum AccountKinds {
    static let all: [AccountKind] = [
        AccountKind(id: "bank", label: "Banco"),
        AccountKind(id: "cash", label: "Efectivo"),
        AccountKind(id: "card", label: "Tarjeta"),
        AccountKind(id: "investment", label: "Inversión"),
        AccountKind(id: "crypto", label: "Cripto"),
        AccountKind(id: "loan", label: "Préstamo"),
    ]

    static func label(_ key: String) -> String {
        all.first { $0.id == key }?.label ?? key.capitalized
    }

    static func icon(_ key: String) -> String {
        switch key {
        case "bank": return "building.columns"
        case "cash": return "banknote"
        case "card": return "creditcard"
        case "investment": return "chart.line.uptrend.xyaxis"
        case "crypto": return "bitcoinsign.circle"
        case "loan": return "percent"
        default: return "wallet.pass"
        }
    }
}

struct FinanceHeader: View {
    let title: String
    let onClose: () -> Void
    var onAdd: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Palette.soft))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Volver al hub")
            Text(title).pageTitleStyle(size: 25)
            Spacer()
            if let onAdd {
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Palette.soft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Añadir")
            }
        }
        .padding(.top, 8)
    }
}
#endif
