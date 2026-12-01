#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import FinanceKit
import HubCore

struct SettingsView: View {
    @ObservedObject var store: FinanceStore
    let webURL: URL
    let onClose: () -> Void

    @AppStorage("finance.appearance") private var appearance = "dark"
    @AppStorage("finance.faceid") private var faceID = true
    @Environment(\.dismiss) private var dismiss
    @State private var showBanks = false
    @State private var showCategories = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    CaptionLabel(text: "Apariencia")
                    SoftSegmented(
                        options: [(key: "dark", label: "Oscuro"), (key: "light", label: "Claro")],
                        selection: $appearance
                    )
                    .frame(maxWidth: 260)
                }

                VStack(spacing: 10) {
                    CaptionLabel(text: "Tamaño de letra")
                    FontSizePicker()
                }

                VStack(spacing: 0) {
                    row("folder", "Categorías") { showCategories = true }
                    Hairline()
                    row("building.columns", "Bancos conectados") { showBanks = true }
                    Hairline()
                    HStack(spacing: 14) {
                        Image(systemName: "faceid")
                            .hubFont(\.body, weight: .light)
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 20)
                        Text("Bloqueo con Face ID")
                            .hubFont(\.subhead)
                        Spacer(minLength: 0)
                        SquareCheck(isOn: $faceID)
                    }
                    .padding(.vertical, 15)
                }
                .padding(.horizontal, 18)
                .glassCard(radius: 22)

                VStack(spacing: 0) {
                    row("square.grid.2x2", "Volver al Hub") {
                        dismiss()
                        onClose()
                    }
                }
                .padding(.horizontal, 18)
                .glassCard(radius: 22)

                Text("Finance v" + HubCatalog.financeVersion)
                    .hubFont(\.caption2, digits: true)
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 30)
            .padding(.bottom, 28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .sheet(isPresented: $showCategories) { CategoriesView(store: store) }
        .sheet(isPresented: $showBanks) { BankConnectionsView(store: store, webURL: webURL) }
    }

    private func row(
        _ symbol: String,
        _ title: String,
        tint: Color = Palette.textPrimary,
        chevron: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .hubFont(\.body, weight: .light)
                    .foregroundStyle(tint == Palette.textPrimary ? Palette.textTertiary : tint)
                    .frame(width: 20)
                Text(title)
                    .hubFont(\.subhead)
                    .foregroundStyle(tint)
                Spacer(minLength: 0)
                if chevron {
                    Image(systemName: "chevron.right")
                        .hubFont(\.caption2, weight: .light)
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
