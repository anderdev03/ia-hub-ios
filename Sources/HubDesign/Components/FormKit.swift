#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

public struct PulseDot: View {
    let color: Color
    let size: CGFloat
    let loading: Bool

    public init(color: Color, size: CGFloat, loading: Bool) {
        self.color = color
        self.size = size
        self.loading = loading
    }

    @State private var dim = false

    public var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .opacity(loading && dim ? 0.2 : 1)
            .animation(loading ? .easeInOut(duration: 0.55).repeatForever(autoreverses: true) : .default, value: dim)
            .onAppear { dim = loading }
            .onChange(of: loading) { value in dim = value }
    }
}

public struct DotTab: View {
    let title: String
    let selected: Bool
    var loading = false
    var flexible = true

    public init(title: String, selected: Bool, loading: Bool = false, flexible: Bool = true) {
        self.title = title
        self.selected = selected
        self.loading = loading
        self.flexible = flexible
    }

    public var body: some View {
        VStack(spacing: 5) {
            Text(title)
                .hubFont(\.footnote, weight: selected ? .semibold : .regular)
                .foregroundStyle(selected ? Palette.textPrimary : Palette.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            PulseDot(color: selected ? Palette.accent : Color.clear, size: 4, loading: selected && loading)
        }
        .frame(maxWidth: flexible ? CGFloat.infinity : nil)
        .contentShape(Rectangle())
    }
}

public struct SoftSegmented<Value: Hashable>: View {
    let options: [(key: Value, label: String)]
    @Binding var selection: Value
    @Namespace private var lens

    public init(options: [(key: Value, label: String)], selection: Binding<Value>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let active = option.key == selection
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { selection = option.key }
                } label: {
                    Text(option.label)
                        .hubFont(\.caption2, weight: .semibold)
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

public struct AmountField: View {
    @Binding var text: String
    var tint: Color
    var negative: Binding<Bool>?

    @FocusState private var focused: Bool

    public init(text: Binding<String>, tint: Color, negative: Binding<Bool>? = nil) {
        self._text = text
        self.tint = tint
        self.negative = negative
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 6) {
            if let negative {
                Button { negative.wrappedValue.toggle() } label: {
                    Text(negative.wrappedValue ? "−" : "+")
                        .hubFont(\.title2, weight: .semibold)
                        .foregroundStyle(negative.wrappedValue ? Palette.rose : Palette.sage)
                        .frame(width: 36, height: 36)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .accessibilityLabel(negative.wrappedValue ? "Restar al saldo" : "Sumar al saldo")
            }
            Text(text.isEmpty ? "0" : text)
                .hubFont(\.hero, weight: .bold, digits: true)
                .lineLimit(1)
                .opacity(0)
                .overlay(alignment: .leading) {
                    TextField("0", text: $text, prompt: Text("0").foregroundColor(tint.opacity(0.25)))
                        .hubFont(\.hero, weight: .bold, digits: true)
                        .keyboardType(.decimalPad)
                        .foregroundStyle(tint)
                        .tint(Color.clear)
                        .focused($focused)
                        .accessibilityLabel("Importe")
                }
            Text("€")
                .hubFont(\.title, weight: .semibold)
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

    public static func sanitize(_ raw: String) -> String {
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
    public func underlined(active: Bool = false) -> some View {
        self
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(active ? Palette.accent : Palette.glassBorder)
                    .frame(height: 1)
            }
    }
}

public struct FieldRow<Content: View>: View {
    let symbol: String
    let content: Content

    public init(symbol: String, @ViewBuilder content: () -> Content) {
        self.symbol = symbol
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .hubFont(\.subhead, weight: .light)
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 18)
            content
        }
    }
}

public struct PickerButton: View {
    let placeholder: String
    let value: String?
    var centered = false
    let action: () -> Void

    public init(placeholder: String, value: String?, centered: Bool = false, action: @escaping () -> Void) {
        self.placeholder = placeholder
        self.value = value
        self.centered = centered
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(value ?? placeholder)
                .hubFont(\.subhead)
                .foregroundStyle(value != nil ? Palette.textPrimary : Palette.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

public struct RoundButton: View {
    var symbol = "checkmark"
    let label: String
    var danger = false
    var disabled = false
    var saving = false
    let action: () -> Void

    public init(
        symbol: String = "checkmark",
        label: String,
        danger: Bool = false,
        disabled: Bool = false,
        saving: Bool = false,
        action: @escaping () -> Void
    ) {
        self.symbol = symbol
        self.label = label
        self.danger = danger
        self.disabled = disabled
        self.saving = saving
        self.action = action
    }

    public var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            ZStack {
                if saving {
                    ProgressView().tint(danger ? Palette.textPrimary : Palette.onAccentFill)
                } else {
                    Image(systemName: symbol)
                        .hubFont(\.title3, weight: danger ? .light : .regular)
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

public struct SquareCheck: View {
    @Binding var isOn: Bool

    public init(isOn: Binding<Bool>) {
        self._isOn = isOn
    }

    public var body: some View {
        Button {
            Haptics.selection()
            isOn.toggle()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Tokens.Radius.xs, style: .continuous)
                    .fill(isOn ? Palette.accentFill : Color.clear)
                RoundedRectangle(cornerRadius: Tokens.Radius.xs, style: .continuous)
                    .strokeBorder(isOn ? Color.clear : Palette.textTertiary.opacity(0.7), lineWidth: 1.5)
                if isOn {
                    Image(systemName: "checkmark")
                        .hubFont(\.caption2, weight: .light)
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

public struct ChipChoice: View {
    let title: String
    let active: Bool
    let action: () -> Void

    public init(title: String, active: Bool, action: @escaping () -> Void) {
        self.title = title
        self.active = active
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .hubFont(\.caption2, weight: .semibold)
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

public struct FormSheet<Content: View>: View {
    let content: Content

    @State private var contentHeight: CGFloat = 520

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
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

public struct UnderlineField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    @FocusState private var focused: Bool

    public init(placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) {
        self.placeholder = placeholder
        self._text = text
        self.keyboard = keyboard
    }

    public var body: some View {
        TextField(
            placeholder,
            text: $text,
            prompt: Text(placeholder).foregroundColor(Palette.textTertiary.opacity(0.7))
        )
        .hubFont(\.callout)
        .keyboardType(keyboard)
        .multilineTextAlignment(.center)
        .focused($focused)
        .underlined(active: focused)
    }
}

public struct FormCaption: View {
    let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .hubFont(\.caption2)
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
    }
}

public struct FormError: View {
    let message: String?

    public init(message: String?) {
        self.message = message
    }

    public var body: some View {
        if let message {
            Text(message)
                .hubFont(\.caption)
                .foregroundStyle(Palette.rose)
                .multilineTextAlignment(.center)
        }
    }
}

public enum GridIcon {
    case none
    case symbol(String)
    case view(AnyView)
}

public struct GridPickerItem: Identifiable {
    public let id: String
    public let label: String
    public var hint: String?
    public var icon: GridIcon = .none

    public init(id: String, label: String, hint: String? = nil, icon: GridIcon = .none) {
        self.id = id
        self.label = label
        self.hint = hint
        self.icon = icon
    }
}

public struct GridPickerSection: Identifiable {
    public let id: String
    public var title: String?
    public var items: [GridPickerItem]

    public init(id: String, title: String? = nil, items: [GridPickerItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

public struct GridPickerSheet: View {
    let sections: [GridPickerSection]
    let selected: String
    var compact = false
    let onSelect: (String) -> Void

    public init(sections: [GridPickerSection], selected: String, compact: Bool = false, onSelect: @escaping (String) -> Void) {
        self.sections = sections
        self.selected = selected
        self.compact = compact
        self.onSelect = onSelect
    }

    @Environment(\.dismiss) private var dismiss

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: compact ? 4 : 3)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        if let title = section.title {
                            Text(title.uppercased())
                                .hubFont(\.micro, weight: .semibold)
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
                        .hubFont(\.footnote)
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

    private var iconFont: KeyPath<Tokens.FontSize, CGFloat> {
        compact ? \Tokens.FontSize.subhead : \Tokens.FontSize.headline
    }

    private var labelFont: KeyPath<Tokens.FontSize, CGFloat> {
        compact ? \Tokens.FontSize.caption2 : \Tokens.FontSize.caption
    }

    private func cell(_ item: GridPickerItem) -> some View {
        let active = item.id == selected
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
        let fill: Color = active ? Palette.accent.opacity(0.16) : Palette.soft
        return Button {
            onSelect(item.id)
            dismiss()
        } label: {
            cellLabel(item, active: active)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)
                .padding(.vertical, compact ? 9 : 12)
                .background(shape.fill(fill))
                .overlay {
                    if active { shape.strokeBorder(Palette.accent.opacity(0.55), lineWidth: 1.5) }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private func cellLabel(_ item: GridPickerItem, active: Bool) -> some View {
        let size: CGFloat = compact ? 32 : 40
        let iconColor: Color = active ? Palette.accent : Palette.textSecondary
        let textColor: Color = active ? Palette.accent : Palette.textPrimary
        return VStack(spacing: 6) {
            ZStack {
                Circle().fill(Palette.glassFill)
                glyph(item.icon)
                    .hubFont(iconFont, weight: .light)
                    .foregroundStyle(iconColor)
            }
            .frame(width: size, height: size)
            Text(item.label)
                .hubFont(labelFont, weight: .medium)
                .foregroundStyle(textColor)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if let hint = item.hint {
                Text(hint)
                    .hubFont(\.micro)
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func glyph(_ icon: GridIcon) -> some View {
        switch icon {
        case .none:
            EmptyView()
        case .symbol(let name):
            Image(systemName: name).hubFont(iconFont, weight: .light)
        case .view(let content):
            content
        }
    }
}

public struct DateSheet: View {
    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    public init(date: Binding<Date>) {
        self._date = date
    }

    public var body: some View {
        DatePicker("", selection: $date, displayedComponents: .date)
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(Palette.accent)
            .onChange(of: date) { _ in dismiss() }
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
#endif
