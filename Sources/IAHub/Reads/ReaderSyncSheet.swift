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
    @Published var devices: [DeviceRow] = []
    @Published var candidates: [CandidateRow] = []
    @Published var usingForced = false
    @Published var annotations = ""

    struct DeviceRow: Identifiable {
        let id: String
        let deviceID: String
        let title: String
        let detail: String
        let isThisDevice: Bool
    }

    struct CandidateRow: Identifiable {
        let id: String
        let title: String
        let detail: String
    }

    var onUseCandidate: (String) -> Void = { _ in }
    var onHideDevice: (String) -> Void = { _ in }
    var onClearForced: () -> Void = {}
    var onPush: () -> Void = {}
    var onPull: () -> Void = {}
}

struct ReaderSyncContent: View {
    @ObservedObject var model: ReaderSyncModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sincronizar")
                .hubFont(\.headline, design: .serif, italic: true)
                .foregroundStyle(Palette.sage)
            VStack(alignment: .leading, spacing: 10) {
                row("Servidor", model.loading ? "Consultando…" : model.server)
                row("Este dispositivo", model.local)
            }
            if !model.devices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Dispositivos")
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                    ForEach(model.devices) { device in
                        HStack(spacing: 8) {
                            Image(systemName: device.isThisDevice ? "ipad" : "book.closed")
                                .hubFont(\.caption, weight: .light)
                                .foregroundStyle(Palette.textTertiary)
                                .frame(width: 18)
                            Text(device.title)
                                .hubFont(\.footnote, weight: device.isThisDevice ? .semibold : .regular)
                            Spacer(minLength: 6)
                            Text(device.detail)
                                .hubFont(\.caption, digits: true)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .contextMenu {
                            if !device.isThisDevice {
                                Button(role: .destructive) {
                                    model.onHideDevice(device.deviceID)
                                } label: {
                                    Label("Ocultar este dispositivo", systemImage: "eye.slash")
                                }
                            }
                        }
                    }
                }
            }
            if !model.annotations.isEmpty {
                Text(model.annotations)
                    .hubFont(\.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.candidates.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Este libro no está en el servidor con este id. ¿Es alguno de estos?")
                        .hubFont(\.caption)
                        .foregroundStyle(Palette.textSecondary)
                    ForEach(model.candidates) { candidate in
                        Button {
                            Haptics.tap()
                            model.onUseCandidate(candidate.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(candidate.title).hubFont(\.footnote, weight: .semibold).lineLimit(1)
                                    Text(candidate.detail).hubFont(\.caption2).foregroundStyle(Palette.textSecondary).lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                Text("Usar")
                                    .hubFont(\.caption, weight: .semibold)
                                    .foregroundStyle(Palette.accent)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .softFill(radius: 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if model.usingForced {
                Button {
                    model.onClearForced()
                } label: {
                    Text("Volver al id automático del libro")
                        .hubFont(\.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                .buttonStyle(.plain)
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
