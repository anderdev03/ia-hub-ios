#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import HubDesign

struct PulseDot: View {
    let color: Color
    let size: CGFloat
    let loading: Bool

    @State private var dim = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .opacity(loading && dim ? 0.2 : 1)
            .animation(loading ? .easeInOut(duration: 0.55).repeatForever(autoreverses: true) : .default, value: dim)
            .onAppear { dim = loading }
            .onChange(of: loading) { value in dim = value }
    }
}

struct DotTab: View {
    let title: String
    let selected: Bool
    var loading = false
    var flexible = true

    var body: some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.system(size: Tokens.FontSize.footnote, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Palette.textPrimary : Palette.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            PulseDot(color: selected ? Palette.accent : Color.clear, size: 4, loading: selected && loading)
        }
        .frame(maxWidth: flexible ? CGFloat.infinity : nil)
        .contentShape(Rectangle())
    }
}

struct SoftSegmented<Value: Hashable>: View {
    let options: [(key: Value, label: String)]
    @Binding var selection: Value
    @Namespace private var lens

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let active = option.key == selection
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { selection = option.key }
                } label: {
                    Text(option.label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(active ? Palette.accent : Palette.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if active {
                                Capsule()
                                    .fill(Palette.accent.opacity(0.18))
                                    .matchedGeometryEffect(id: "lens", in: lens)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Palette.soft))
    }
}

struct AmountField: View {
    @Binding var text: String
    var tint: Color
    var negative: Binding<Bool>?

    @FocusState private var focused: Bool

    private static let font = Font.system(size: 56, weight: .bold).monospacedDigit()

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            if let negative {
                Button { negative.wrappedValue.toggle() } label: {
                    Text(negative.wrappedValue ? "−" : "+")
                        .font(.system(size: Tokens.FontSize.title2, weight: .semibold))
                        .foregroundStyle(negative.wrappedValue ? Palette.rose : Palette.sage)
                        .frame(width: 36, height: 36)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .accessibilityLabel(negative.wrappedValue ? "Restar al saldo" : "Sumar al saldo")
            }
            Text(text.isEmpty ? "0" : text)
                .font(Self.font)
                .lineLimit(1)
                .opacity(0)
                .overlay(alignment: .leading) {
                    TextField("0", text: $text, prompt: Text("0").foregroundColor(tint.opacity(0.25)))
                        .font(Self.font)
                        .keyboardType(.decimalPad)
                        .foregroundStyle(tint)
                        .tint(Color.clear)
                        .focused($focused)
                        .accessibilityLabel("Importe")
                }
            Text("€")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(tint.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onChange(of: text) { value in
            let clean = Self.sanitize(value)
            if clean != value { text = clean }
        }
    }

    static func sanitize(_ raw: String) -> String {
        var integer = ""
        var decimals = ""
        var hasSeparator = false
        for character in raw {
            if character == "," || character == "." {
                hasSeparator = true
            } else if character.isASCII, character.isNumber {
                if hasSeparator {
                    if decimals.count < 2 { decimals.append(character) }
                } else if integer.count < 9 {
                    integer.append(character)
                }
            }
        }
        return hasSeparator ? integer + "," + decimals : integer
    }
}

extension View {
    func underlined(active: Bool = false) -> some View {
        self
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(active ? Palette.accent : Palette.glassBorder)
                    .frame(height: 1)
            }
    }
}

struct FieldRow<Content: View>: View {
    let symbol: String
    let content: Content

    init(symbol: String, @ViewBuilder content: () -> Content) {
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 18)
            content
        }
    }
}

struct PickerButton: View {
    let placeholder: String
    let value: String?
    var centered = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(value ?? placeholder)
                .font(.system(size: 14))
                .foregroundStyle(value != nil ? Palette.textPrimary : Palette.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct RoundButton: View {
    var symbol = "checkmark"
    let label: String
    var danger = false
    var disabled = false
    var saving = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            ZStack {
                if saving {
                    ProgressView().tint(danger ? Palette.textPrimary : Palette.onAccentFill)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: danger ? .light : .regular))
                }
            }
            .foregroundStyle(danger ? Palette.textPrimary : Palette.onAccentFill)
            .frame(width: 56, height: 56)
            .glassCircle(tint: danger ? Palette.rose.opacity(0.45) : Palette.accentFill)
        }
        .buttonStyle(.plain)
        .disabled(disabled || saving)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(label)
    }
}

struct SquareCheck: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            Haptics.selection()
            isOn.toggle()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isOn ? Palette.accentFill : Color.clear)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isOn ? Color.clear : Palette.textTertiary.opacity(0.7), lineWidth: 1.5)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .light))
                        .foregroundStyle(Palette.onAccentFill)
                }
            }
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Activado" : "Desactivado")
    }
}

struct ChipChoice: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? Palette.onAccentFill : Palette.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(active ? Palette.accentFill : Palette.soft))
        }
        .buttonStyle(.plain)
    }
}

struct FormSheet<Content: View>: View {
    let content: Content

    @State private var contentHeight: CGFloat = 520

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) { content }
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 14)
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { contentHeight = proxy.size.height }
                            .onChange(of: proxy.size.height) { value in contentHeight = value }
                    }
                )
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(contentHeight + 8)])
        .presentationDragIndicator(.visible)
        .sheetSurface()
    }
}

struct UnderlineField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    @FocusState private var focused: Bool

    var body: some View {
        TextField(
            placeholder,
            text: $text,
            prompt: Text(placeholder).foregroundColor(Palette.textTertiary.opacity(0.7))
        )
        .font(.system(size: 16))
        .keyboardType(keyboard)
        .multilineTextAlignment(.center)
        .focused($focused)
        .underlined(active: focused)
    }
}

struct FormCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
    }
}

struct FormError: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(Tokens.Typography.caption)
                .foregroundStyle(FinanceStyle.expense)
                .multilineTextAlignment(.center)
        }
    }
}

struct ColorSheet: View {
    let selected: String?
    let onSelect: (String?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ForEach(AccountPalettes.groups, id: \.name) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        CaptionLabel(text: group.name)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 10) {
                            ForEach(group.colors, id: \.self) { hex in
                                Button {
                                    Haptics.selection()
                                    onSelect(hex)
                                    dismiss()
                                } label: {
                                    Circle()
                                        .fill(Color(hexString: hex) ?? Palette.liquid)
                                        .aspectRatio(1, contentMode: .fit)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Palette.accent, lineWidth: selected == hex ? 2 : 0)
                                                .padding(-4)
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(hex)
                            }
                        }
                    }
                }
                Button {
                    onSelect(nil)
                    dismiss()
                } label: {
                    Text("Color automático")
                        .font(.system(size: Tokens.FontSize.caption, weight: .semibold))
                        .foregroundStyle(selected == nil ? Palette.onAccentFill : Palette.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(selected == nil ? Palette.accentFill : Palette.soft))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .sheetSurface()
    }
}

enum GridIcon {
    case none
    case symbol(String)
    case category(String?)
}

struct GridPickerItem: Identifiable {
    let id: String
    let label: String
    var hint: String?
    var icon: GridIcon = .none
}

struct GridPickerSection: Identifiable {
    let id: String
    var title: String?
    var items: [GridPickerItem]
}

struct GridPickerSheet: View {
    let sections: [GridPickerSection]
    let selected: String
    var compact = false
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: compact ? 4 : 3)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        if let title = section.title {
                            Text(title.uppercased())
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(1.2)
                                .foregroundStyle(Palette.textTertiary)
                                .padding(.horizontal, 4)
                        }
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(section.items) { item in cell(item) }
                        }
                    }
                }
                if sections.allSatisfy({ $0.items.isEmpty }) {
                    Text("No hay opciones disponibles.")
                        .font(Tokens.Typography.footnote)
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 28)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
    }

    private func cell(_ item: GridPickerItem) -> some View {
        let active = item.id == selected
        let size: CGFloat = compact ? 32 : 40
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            onSelect(item.id)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(Palette.glassFill)
                    glyph(item.icon)
                        .font(.system(size: compact ? 14 : 17, weight: .light))
                        .foregroundStyle(active ? Palette.accent : Palette.textSecondary)
                }
                .frame(width: size, height: size)
                Text(item.label)
                    .font(.system(size: compact ? 10.5 : 12, weight: .medium))
                    .foregroundStyle(active ? Palette.accent : Palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                if let hint = item.hint {
                    Text(hint)
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
            .padding(.vertical, compact ? 9 : 12)
            .background(shape.fill(active ? Palette.accent.opacity(0.16) : Palette.soft))
            .overlay {
                if active { shape.strokeBorder(Palette.accent.opacity(0.55), lineWidth: 1.5) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func glyph(_ icon: GridIcon) -> some View {
        switch icon {
        case .none:
            EmptyView()
        case .symbol(let name):
            Image(systemName: name).font(.system(size: compact ? 14 : 17, weight: .light))
        case .category(let name):
            CategoryGlyph(name: name)
        }
    }
}

struct DateSheet: View {
    @Binding var day: Day
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DatePicker("", selection: $day.asDate, displayedComponents: .date)
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(Palette.accent)
            .onChange(of: day) { _ in dismiss() }
            .environment(\.locale, Locale(identifier: "es_ES"))
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .sheetSurface()
    }
}

enum PickerSections {
    private static let accountTitles: [(key: String, title: String, types: [String])] = [
        ("liquid", "Líquido", ["bank", "cash", "card"]),
        ("investment", "Inversión", ["investment", "crypto"]),
    ]

    static func accounts(_ accounts: [Account], excluding excluded: String? = nil) -> [GridPickerSection] {
        let usable = accounts.filter { !$0.isArchived && $0.id != excluded }

        func item(_ account: Account) -> GridPickerItem {
            let hint = (account.entity?.isEmpty == false ? account.entity : nil) ?? AccountKinds.label(account.type)
            return GridPickerItem(
                id: account.id,
                label: account.name,
                hint: hint,
                icon: .symbol(AccountKinds.icon(account.type))
            )
        }

        var used = Set<String>()
        var sections: [GridPickerSection] = []
        for group in accountTitles {
            let list = usable.filter { group.types.contains($0.type) }
            list.forEach { used.insert($0.id) }
            if !list.isEmpty {
                sections.append(GridPickerSection(id: group.key, title: group.title, items: list.map(item)))
            }
        }
        let rest = usable.filter { !used.contains($0.id) }
        if !rest.isEmpty {
            sections.append(GridPickerSection(id: "other", title: "Otras cuentas", items: rest.map(item)))
        }
        return sections
    }

    static func categories(
        _ tree: [FinanceCategory],
        kind: TransactionKind,
        required: Bool,
        emptyLabel: String = "Sin categoría"
    ) -> [GridPickerSection] {
        var roots: [GridPickerItem] = []
        var groupKeys: [String] = []
        var groups: [String: [GridPickerItem]] = [:]

        func leaf(_ category: FinanceCategory) -> GridPickerItem {
            GridPickerItem(id: category.id, label: category.name, icon: .category(category.icon))
        }

        func walk(_ node: FinanceCategory, path: [String]) {
            guard (node.type ?? "expense") == kind.rawValue else { return }
            if !node.children.isEmpty {
                for child in node.children { walk(child, path: path + [node.name]) }
                return
            }
            if path.isEmpty {
                roots.append(leaf(node))
                return
            }
            let key = path.joined(separator: " · ")
            if groups[key] == nil { groupKeys.append(key) }
            groups[key, default: []].append(leaf(node))
        }

        for category in tree { walk(category, path: []) }

        var sections: [GridPickerSection] = []
        var head: [GridPickerItem] = []
        if !required { head.append(GridPickerItem(id: "", label: emptyLabel, icon: .symbol("nosign"))) }
        head.append(contentsOf: roots)
        if !head.isEmpty { sections.append(GridPickerSection(id: "__none", title: nil, items: head)) }
        for key in groupKeys {
            sections.append(GridPickerSection(id: key, title: key, items: groups[key] ?? []))
        }
        return sections
    }
}

enum DayLabel {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    static func text(_ day: Day) -> String {
        if day == Day.today() { return "Hoy" }
        return formatter.string(from: day.date())
    }
}
#endif
