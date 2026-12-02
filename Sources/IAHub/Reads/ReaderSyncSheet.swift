#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

@MainActor
final class ReaderSyncModel: ObservableObject {
    @Published var loading = true
    @Published var working = false
    @Published var server = ""
    @Published var local = ""
    @Published var message: String?
    @Published var canPull = false
    @Published var failed = false

    var onPush: () -> Void = {}
    var onPull: () -> Void = {}
}

struct ReaderSyncSheet: View {
    @ObservedObject var model: ReaderSyncModel
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Sincronizar")
                    .hubFont(\.headline, design: .serif, italic: true)
                    .foregroundStyle(Palette.sage)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .hubFont(\.subhead, weight: .semibold)
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 36, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar")
            }
            VStack(alignment: .leading, spacing: 10) {
                row("Servidor", model.loading ? "Consultando…" : model.server)
                row("Este dispositivo", model.local)
            }
            VStack(spacing: 10) {
                action(
                    "Enviar mi posición",
                    detail: "Sube dónde vas ahora al servidor",
                    symbol: "arrow.up.circle",
                    enabled: !model.working && !model.loading
                ) { model.onPush() }
                action(
                    "Traer la del servidor",
                    detail: "Salta a donde está el servidor",
                    symbol: "arrow.down.circle",
                    enabled: !model.working && !model.loading && model.canPull
                ) { model.onPull() }
            }
            if let message = model.message {
                Text(message)
                    .hubFont(\.footnote)
                    .foregroundStyle(model.failed ? Palette.rose : Palette.sage)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, alignment: .top)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: SheetHeightKey.self, value: proxy.size.height)
            }
        )
        .onPreferenceChange(SheetHeightKey.self) { value in
            if value > 0 { height = value }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(Palette.textPrimary)
        .modifier(CompactSheet(height: height))
        .sheetSurface()
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .hubFont(\.caption2)
                .foregroundStyle(Palette.textTertiary)
            Text(value)
                .hubFont(\.subhead, digits: true)
                .foregroundStyle(Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func action(_ title: String, detail: String, symbol: String, enabled: Bool, run: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            run()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .hubFont(\.title3, weight: .light)
                    .foregroundStyle(Palette.accent)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).hubFont(\.subhead, weight: .semibold)
                    Text(detail)
                        .hubFont(\.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .softFill(radius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}
#endif
