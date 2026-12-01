#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import HubDesign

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
                        .hubFont(\.caption, weight: .semibold)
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

extension GridIcon {
    static func category(_ name: String?) -> GridIcon {
        .view(AnyView(CategoryGlyph(name: name)))
    }
}

extension DateSheet {
    init(day: Binding<Day>) {
        self.init(date: day.asDate)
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
