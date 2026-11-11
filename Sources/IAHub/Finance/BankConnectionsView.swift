#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

private struct LinkTarget: Identifiable {
    let connectionId: String
    let link: BankAccountLink

    var id: String { connectionId + "|" + link.externalAccountId }
}

struct BankConnectionsView: View {
    @ObservedObject var store: FinanceStore
    let webURL: URL

    @State private var connections: [BankConnection] = []
    @State private var details: [String: BankConnectionDetail] = [:]
    @State private var expanded: String?
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var syncing: String?
    @State private var results: [String: String] = [:]
    @State private var toDelete: BankConnection?
    @State private var linkTarget: LinkTarget?
    @State private var showWeb = false

    var body: some View {
        SheetContainer(title: "Bancos conectados", headless: true) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bancos conectados").pageTitleStyle(size: 24)
                    Text("Sincroniza tus movimientos bancarios")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                }
                ErrorLine(message: errorMessage)
                if loading && connections.isEmpty {
                    SkeletonCard(height: 110)
                } else if connections.isEmpty && errorMessage == nil {
                    Text("Aún no has conectado ningún banco.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
                ForEach(connections) { connection in card(connection) }
                Button { showWeb = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 13, weight: .light))
                        Text("Conectar un banco")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(Palette.accent.opacity(0.14)))
                }
                .buttonStyle(.plain)
                Text("La conexión con un banco nuevo se autoriza en la web del banco y se completa en la versión web.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textTertiary)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: connections)
        .task { await load() }
        .sheet(item: $linkTarget) { target in
            GridPickerSheet(
                sections: [GridPickerSection(id: "__none", title: nil, items: [GridPickerItem(id: "", label: "Sin vincular", icon: .symbol("nosign"))])]
                    + PickerSections.accounts(store.activeAccounts),
                selected: target.link.accountId ?? ""
            ) { choice in
                Task { await link(target, to: choice) }
            }
        }
        .fullScreenCover(isPresented: $showWeb) {
            WebScreen(title: "Bancos conectados", url: webURL.appendingPathComponent("bank-connections")) {
                showWeb = false
                Task { await load() }
            }
        }
        .confirmationDialog(
            "¿Desvincular este banco?",
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Desvincular", role: .destructive) {
                if let connection = toDelete { Task { await remove(connection) } }
                toDelete = nil
            }
            Button("Cancelar", role: .cancel) { toDelete = nil }
        } message: {
            Text("Dejará de sincronizar. Tus movimientos ya importados se conservan.")
        }
    }

    private func card(_ connection: BankConnection) -> some View {
        let open = expanded == connection.id
        let tint = connection.isHealthy ? FinanceStyle.income : FinanceStyle.expense
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "building.columns")
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Palette.soft))
                VStack(alignment: .leading, spacing: 2) {
                    Text(connection.institutionName).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(results[connection.id] ?? "Creada el " + dateText(connection.createdAt))
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(connection.statusLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(tint.opacity(0.14)))
            }
            HStack(spacing: 8) {
                SoftChip(title: syncing == connection.id ? "Sincronizando…" : "Sincronizar", systemImage: "arrow.triangle.2.circlepath") {
                    Task { await sync(connection) }
                }
                .disabled(syncing != nil)
                SoftChip(title: "Cuentas", systemImage: open ? "chevron.up" : "chevron.down", selected: open) {
                    withAnimation(.easeInOut(duration: 0.25)) { expanded = open ? nil : connection.id }
                    if !open { Task { await loadDetail(connection.id) } }
                }
                Spacer(minLength: 0)
                SoftChip(title: "Desvincular", systemImage: "trash") { toDelete = connection }
            }
            if open {
                VStack(spacing: 0) {
                    let accounts = details[connection.id]?.accounts ?? []
                    if accounts.isEmpty {
                        Text(details[connection.id] == nil ? "Cargando…" : "Sin cuentas en esta conexión.")
                            .font(.caption)
                            .foregroundStyle(Palette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    }
                    ForEach(accounts) { account in
                        Hairline()
                        Button {
                            linkTarget = LinkTarget(connectionId: connection.id, link: account)
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(account.name ?? account.maskedIban ?? "Cuenta").font(.subheadline).lineLimit(1)
                                    Text(account.maskedIban ?? account.currency)
                                        .font(.system(size: 11))
                                        .foregroundStyle(Palette.textTertiary)
                                }
                                Spacer(minLength: 8)
                                Text(accountName(account.accountId) ?? "Sin vincular")
                                    .font(.system(size: 12))
                                    .foregroundStyle(account.accountId == nil ? Palette.textTertiary : Palette.accent)
                                    .lineLimit(1)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .light))
                                    .foregroundStyle(Palette.textTertiary)
                            }
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }

    private func accountName(_ id: String?) -> String? {
        guard let id else { return nil }
        return store.accounts.first { $0.id == id }?.name
    }

    private func dateText(_ raw: String) -> String {
        guard let day = Day(key: String(raw.prefix(10))) else { return "—" }
        return DayLabel.text(day)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            connections = try await store.client.bankConnections()
            errorMessage = nil
        } catch let error as FinanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "No se pudieron cargar los bancos."
        }
    }

    private func loadDetail(_ id: String) async {
        if let detail = try? await store.client.bankConnection(id: id) {
            details[id] = detail
        }
    }

    private func sync(_ connection: BankConnection) async {
        syncing = connection.id
        defer { syncing = nil }
        do {
            let result = try await store.client.syncBankConnection(id: connection.id)
            results[connection.id] = "Sincronizado · " + result.summary
            Haptics.success()
            store.didMutate()
            await loadDetail(connection.id)
        } catch let error as FinanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "No se pudo sincronizar."
        }
    }

    private func link(_ target: LinkTarget, to choice: String) async {
        do {
            try await store.client.linkBankAccount(
                connectionId: target.connectionId,
                externalAccountId: target.link.externalAccountId,
                accountId: choice.isEmpty ? nil : choice
            )
            Haptics.success()
            await loadDetail(target.connectionId)
        } catch let error as FinanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "No se pudo vincular la cuenta."
        }
    }

    private func remove(_ connection: BankConnection) async {
        do {
            try await store.client.deleteBankConnection(id: connection.id)
            withAnimation(.easeInOut(duration: 0.3)) { connections.removeAll { $0.id == connection.id } }
            Haptics.success()
        } catch let error as FinanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "No se pudo desvincular."
        }
    }
}
#endif
