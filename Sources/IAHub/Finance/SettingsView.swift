#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import HubCore

struct SettingsView: View {
    @ObservedObject var store: FinanceStore
    let webURL: URL
    let onOpenWeb: () -> Void
    let onLogout: () -> Void

    @AppStorage("finance.appearance") private var appearance = "dark"
    @Environment(\.dismiss) private var dismiss
    @State private var showBanks = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Apariencia") {
                    Picker("Modo claro / oscuro", selection: $appearance) {
                        Text("Oscuro").tag("dark")
                        Text("Claro").tag("light")
                    }
                    .pickerStyle(.segmented)
                }
                Section("Organización") {
                    NavigationLink {
                        CategoriesView(store: store)
                    } label: {
                        Label("Categorías", systemImage: "folder")
                    }
                    Button {
                        showBanks = true
                    } label: {
                        Label("Bancos conectados", systemImage: "building.columns")
                    }
                    Button {
                        dismiss()
                        onOpenWeb()
                    } label: {
                        Label("Abrir versión web", systemImage: "safari")
                    }
                }
                Section {
                    Button(role: .destructive) {
                        dismiss()
                        onLogout()
                    } label: {
                        Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
                Section {
                    LabeledContent("Versión de Finance", value: HubCatalog.financeVersion)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FinanceBackground())
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
            .fullScreenCover(isPresented: $showBanks) {
                WebScreen(title: "Bancos conectados", url: webURL.appendingPathComponent("bank-connections")) {
                    showBanks = false
                }
            }
        }
    }
}
#endif
