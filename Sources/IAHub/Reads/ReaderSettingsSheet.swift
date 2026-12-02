#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore
import HubDesign
import ReadsKit

struct ReaderSettingsSheet: View {
    @ObservedObject var prefs: ReaderPrefs

    var body: some View {
        SheetContainer(title: "Lectura") {
            ReaderSettingsForm(prefs: prefs)
        }
        .sheetSurface()
    }
}

struct ReaderSettingsForm: View {
    @ObservedObject var prefs: ReaderPrefs

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            section("Tema") { themes }
            section("Texto") {
                stepper("Tamaño", value: "\(prefs.value.fontPercent) %", canDown: prefs.value.fontScale > ReaderSettings.fontScaleRange.lowerBound, canUp: prefs.value.fontScale < ReaderSettings.fontScaleRange.upperBound) {
                    prefs.value.stepFont($0)
                }
                SoftSegmented(
                    options: ReaderFont.allCases.map { (key: $0, label: $0.label) },
                    selection: $prefs.value.font
                )
                stepper("Interlineado", value: String(format: "%.1f", prefs.value.lineHeight), canDown: prefs.value.lineHeight > ReaderSettings.lineHeightRange.lowerBound, canUp: prefs.value.lineHeight < ReaderSettings.lineHeightRange.upperBound) {
                    prefs.value.stepLineHeight($0)
                }
                stepper("Márgenes", value: String(format: "%.2g", prefs.value.margins), canDown: prefs.value.margins > ReaderSettings.marginsRange.lowerBound, canUp: prefs.value.margins < ReaderSettings.marginsRange.upperBound) {
                    prefs.value.stepMargins($0)
                }
            }
            if prefs.value.theme.isDark {
                section("Imágenes en modo oscuro") {
                    SoftSegmented(
                        options: ReaderImageMode.allCases.map { (key: $0, label: $0.label) },
                        selection: $prefs.value.imageMode
                    )
                }
            }
            section("Página") {
                toggle("Texto justificado", $prefs.value.justify)
                toggle("Guionización", $prefs.value.hyphens)
                toggle("Desplazamiento continuo", $prefs.value.scroll)
                toggle("Estilos del libro", $prefs.value.publisherStyles)
            }
            Button("Restablecer") { prefs.value = ReaderSettings() }
                .hubFont(\.subhead)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    private var themes: some View {
        HStack(spacing: 10) {
            ForEach(ReaderTheme.allCases, id: \.self) { theme in
                let on = prefs.value.theme == theme
                Button {
                    Haptics.selection()
                    prefs.value.theme = theme
                } label: {
                    VStack(spacing: 6) {
                        Text("Aa")
                            .font(.system(size: 20, design: .serif))
                            .foregroundStyle(Color(hex: theme.text))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Color(hex: theme.background))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(on ? Palette.accent : Palette.glassBorder, lineWidth: on ? 2 : 1)
                            )
                        Text(theme.label)
                            .hubFont(\.caption2, weight: on ? .semibold : .regular)
                            .foregroundStyle(on ? Palette.accent : Palette.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(theme.label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: title)
            content()
        }
    }

    private func stepper(_ title: String, value: String, canDown: Bool, canUp: Bool, step: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(title).hubFont(\.subhead)
            Spacer()
            stepButton("minus", enabled: canDown) { step(-1) }
            Text(value)
                .hubFont(\.subhead, digits: true)
                .frame(minWidth: 52)
            stepButton("plus", enabled: canUp) { step(1) }
        }
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .hubFont(\.subhead, weight: .light)
                .frame(width: 38, height: 34)
                .softFill(radius: 10)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            Text(title).hubFont(\.subhead)
        }
        .tint(Palette.accent)
    }
}

struct ReadsSettingsSheet: View {
    @ObservedObject var sync: ReadsSync
    private let buildMeta = BuildMeta(
        version: HubCatalog.readsVersion,
        commit: BuildMeta.hub(info: Bundle.main.infoDictionary ?? [:]).commit
    )
    @State private var password = ""

    var body: some View {
        SheetContainer(title: "Ajustes") {
            VStack(alignment: .leading, spacing: 26) {
                syncSection
                VStack(alignment: .leading, spacing: 10) {
                    CaptionLabel(text: "Versión")
                    Text("Reads \(buildMeta.versionText) · \(buildMeta.commitText)")
                        .hubFont(\.footnote, digits: true)
                        .foregroundStyle(Palette.textSecondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    CaptionLabel(text: "Biblioteca")
                    Text("Copia tus EPUB a la carpeta Reads de esta app en Archivos y tira hacia abajo en el inicio para actualizar.")
                        .hubFont(\.footnote)
                        .foregroundStyle(Palette.textSecondary)
                    Button {
                        if let url = URL(string: "shareddocuments://\(ReadsPaths.booksFolder.path)") {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text("Abrir en Archivos")
                            .hubFont(\.subhead, weight: .semibold)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheetSurface()
    }

    private var syncSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            CaptionLabel(text: "Sincronización con KOReader")
            Text("Usa el mismo servidor, usuario y contraseña que el Progress sync de KOReader.")
                .hubFont(\.footnote)
                .foregroundStyle(Palette.textSecondary)
            FieldRow(symbol: "server.rack") {
                TextField("Servidor", text: $sync.server)
                    .hubFont(\.callout)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .underlined()
            }
            FieldRow(symbol: "person") {
                TextField("Usuario", text: $sync.username)
                    .hubFont(\.callout)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .underlined()
            }
            FieldRow(symbol: "key") {
                SecureField(sync.credentials == nil ? "Contraseña" : "Contraseña (guardada)", text: $password)
                    .hubFont(\.callout)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .underlined()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Identificar el libro por")
                    .hubFont(\.caption)
                    .foregroundStyle(Palette.textTertiary)
                SoftSegmented(
                    options: [(key: DocumentMatching.binary, label: "Contenido"), (key: DocumentMatching.filename, label: "Nombre de archivo")],
                    selection: $sync.matching
                )
            }
            HStack(spacing: 18) {
                Button {
                    Task {
                        await sync.test(password: password)
                        if sync.credentials != nil { password = "" }
                    }
                } label: {
                    Text(sync.testing ? "Probando…" : "Guardar y probar")
                        .hubFont(\.subhead, weight: .semibold)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
                .disabled(sync.testing)
                if sync.credentials != nil {
                    Button {
                        sync.signOut()
                        password = ""
                    } label: {
                        Text("Quitar cuenta")
                            .hubFont(\.subhead)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let last = sync.lastCheck {
                Text("Última consulta: \(last)")
                    .hubFont(\.footnote)
                    .foregroundStyle(Palette.textSecondary)
            }
            if let status = sync.status {
                Text(status)
                    .hubFont(\.footnote)
                    .foregroundStyle(status.hasPrefix("Conexión correcta") ? Palette.sage : Palette.rose)
            }
        }
    }
}
#endif
