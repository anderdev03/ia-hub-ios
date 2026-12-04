#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore
import HubDesign
import ReadsKit

struct ReaderSettingsForm: View {
    @ObservedObject var prefs: ReaderPrefs

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            themes
            fontMenu
            Grid(horizontalSpacing: 10, verticalSpacing: 12) {
                GridRow {
                    stepperCell(
                        "Tamaño",
                        value: "\(prefs.value.fontPercent)%",
                        canDown: prefs.value.fontScale > ReaderSettings.fontScaleRange.lowerBound,
                        canUp: prefs.value.fontScale < ReaderSettings.fontScaleRange.upperBound
                    ) { prefs.value.stepFont($0) }
                    stepperCell(
                        "Interlineado",
                        value: String(format: "%.1f", prefs.value.lineHeight),
                        canDown: prefs.value.lineHeight > ReaderSettings.lineHeightRange.lowerBound,
                        canUp: prefs.value.lineHeight < ReaderSettings.lineHeightRange.upperBound
                    ) { prefs.value.stepLineHeight($0) }
                }
                GridRow {
                    stepperCell(
                        "Márgenes",
                        value: String(format: "%.2g", prefs.value.margins),
                        canDown: prefs.value.margins > ReaderSettings.marginsRange.lowerBound,
                        canUp: prefs.value.margins < ReaderSettings.marginsRange.upperBound
                    ) { prefs.value.stepMargins($0) }
                    stepperCell(
                        "Grosor",
                        value: String(format: "%.1f", prefs.value.fontWeight),
                        canDown: prefs.value.fontWeight > ReaderSettings.fontWeightRange.lowerBound,
                        canUp: prefs.value.fontWeight < ReaderSettings.fontWeightRange.upperBound
                    ) { prefs.value.stepFontWeight($0) }
                }
            }
            FlowLayout(hSpacing: 8, vSpacing: 8) {
                flag("Scroll continuo", $prefs.value.scroll)
                flag("Dos columnas", $prefs.value.twoColumns)
                flag("Subrayado en línea", $prefs.value.highlightLine)
                SoftChip(title: "Restablecer", systemImage: "arrow.counterclockwise") {
                    Haptics.selection()
                    prefs.value = ReaderSettings()
                }
            }
            if prefs.value.theme.isDark {
                HStack(spacing: 6) {
                    Text("Imágenes")
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                    ForEach(ReaderImageMode.allCases, id: \.self) { mode in
                        imageChip(mode)
                    }
                }
            }
        }
    }

    private var fontMenu: some View {
        Menu {
            Picker("Fuente", selection: $prefs.value.font) {
                ForEach(ReaderFont.allCases, id: \.self) { font in
                    Text(font.label).tag(font)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text("Fuente")
                    .hubFont(\.caption2)
                    .foregroundStyle(Palette.textTertiary)
                Text(prefs.value.font.label)
                    .hubFont(\.subhead, weight: .semibold)
                    .foregroundStyle(Palette.textPrimary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .hubFont(\.caption2, weight: .light)
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .softFill(radius: 12)
            .contentShape(Rectangle())
        }
    }

    private func imageChip(_ mode: ReaderImageMode) -> some View {
        let on = prefs.value.imageMode == mode
        return Button {
            Haptics.selection()
            prefs.value.imageMode = mode
        } label: {
            Text(mode.label)
                .hubFont(\.caption2, weight: on ? .semibold : .regular)
                .foregroundStyle(on ? Palette.accent : Palette.textTertiary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(on ? Palette.accent.opacity(0.14) : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private var themes: some View {
        HStack(spacing: 10) {
            ForEach(ReaderTheme.allCases, id: \.self) { theme in
                let on = prefs.value.theme == theme
                Button {
                    Haptics.selection()
                    prefs.value.theme = theme
                } label: {
                    VStack(spacing: 5) {
                        Text("Aa")
                            .font(.system(size: 19, design: .serif))
                            .foregroundStyle(Color(hex: theme.text))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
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

    private func stepperCell(_ title: String, value: String, canDown: Bool, canUp: Bool, step: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .hubFont(\.caption2)
                .foregroundStyle(Palette.textTertiary)
                .lineLimit(1)
            HStack(spacing: 0) {
                stepButton("minus", enabled: canDown) { step(-1) }
                Text(value)
                    .hubFont(\.subhead, weight: .semibold, digits: true)
                    .frame(maxWidth: .infinity)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                stepButton("plus", enabled: canUp) { step(1) }
            }
            .padding(2)
            .background(Capsule().fill(Palette.soft))
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .hubFont(\.subhead, weight: .light)
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }

    private func flag(_ title: String, _ binding: Binding<Bool>) -> some View {
        SoftChip(title: title, systemImage: binding.wrappedValue ? "checkmark" : nil, selected: binding.wrappedValue) {
            Haptics.selection()
            binding.wrappedValue.toggle()
        }
    }
}

struct ReadsSettingsSheet: View {
    @ObservedObject var sync: ReadsSync
    @ObservedObject var meta: ReadsMetaSync
    @ObservedObject var library: ReadsLibrary
    private let buildMeta = BuildMeta(
        version: HubCatalog.readsVersion,
        commit: BuildMeta.hub(info: Bundle.main.infoDictionary ?? [:]).commit
    )
    @State private var password = ""

    var body: some View {
        SheetContainer(title: "Ajustes") {
            VStack(alignment: .leading, spacing: 26) {
                syncSection
                hubSection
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

    private var metaIsProblem: Bool {
        switch meta.state {
        case .signedOut, .offline, .failed: return true
        default: return false
        }
    }

    private var metaPendingText: String {
        let count = library.pendingMeta().count
        return count == 0 ? "Nada pendiente de enviar." : "Pendientes de enviar: \(count) \(count == 1 ? "libro" : "libros")."
    }

    private var hubSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaptionLabel(text: "Valoración y fechas")
            Text("Se sincronizan entre tus dispositivos con la cuenta del hub, la misma de Gym. Si ya has iniciado sesión en el hub, no tienes que hacer nada más.")
                .hubFont(\.footnote)
                .foregroundStyle(Palette.textSecondary)
            Text(meta.summary)
                .hubFont(\.footnote)
                .foregroundStyle(metaIsProblem ? Palette.rose : Palette.textSecondary)
            Text(metaPendingText + (meta.report.isEmpty ? "" : " " + meta.report))
                .hubFont(\.caption)
                .foregroundStyle(Palette.textTertiary)
            Button {
                Task { await meta.sync(library: library) }
            } label: {
                Text("Sincronizar ahora")
                    .hubFont(\.subhead, weight: .semibold)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.plain)
            .disabled(meta.state == .syncing)
        }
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
            if let push = sync.lastPush {
                Text("Último envío: \(push)")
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
