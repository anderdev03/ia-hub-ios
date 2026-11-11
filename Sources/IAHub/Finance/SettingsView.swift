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

                VStack(spacing: 0) {
                    row("folder", "Categorías") { showCategories = true }
                    Hairline()
                    row("building.columns", "Bancos conectados") { showBanks = true }
                    Hairline()
                    row("safari", "Abrir versión web") {
                        dismiss()
                        onOpenWeb()
                    }
                    Hairline()
                    HStack(spacing: 14) {
                        Image(systemName: "faceid")
                            .font(.system(size: 15, weight: .light))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 20)
                        Text("Bloqueo con Face ID")
                            .font(.system(size: 14))
                        Spacer(minLength: 0)
                        SquareCheck(isOn: $faceID)
                    }
                    .padding(.vertical, 15)
                }
                .padding(.horizontal, 18)
                .glassCard(radius: 22)

                VStack(spacing: 0) {
                    row("rectangle.portrait.and.arrow.right", "Cerrar sesión", tint: FinanceStyle.expense, chevron: false) {
                        dismiss()
                        onLogout()
                    }
                }
                .padding(.horizontal, 18)
                .glassCard(radius: 22)

                Text("Finance v" + HubCatalog.financeVersion)
                    .font(.system(size: 11))
                    .monospacedDigit()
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
        .fullScreenCover(isPresented: $showBanks) {
            WebScreen(title: "Bancos conectados", url: webURL.appendingPathComponent("bank-connections")) {
                showBanks = false
            }
        }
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
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(tint == Palette.textPrimary ? Palette.textTertiary : tint)
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 14))
                    .foregroundStyle(tint)
                Spacer(minLength: 0)
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .light))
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
