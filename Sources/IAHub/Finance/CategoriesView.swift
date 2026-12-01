#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import FinanceKit

struct CategoryIconDef: Identifiable {
    let id: String
    let label: String
    let symbol: String
}

enum CategoryIcons {
    static let all: [CategoryIconDef] = [
        CategoryIconDef(id: "ShoppingCart", label: "Compras", symbol: "cart"),
        CategoryIconDef(id: "Utensils", label: "Comida", symbol: "fork.knife"),
        CategoryIconDef(id: "Coffee", label: "Café", symbol: "cup.and.saucer"),
        CategoryIconDef(id: "Car", label: "Coche", symbol: "car"),
        CategoryIconDef(id: "Bus", label: "Transporte público", symbol: "bus"),
        CategoryIconDef(id: "Fuel", label: "Combustible", symbol: "fuelpump"),
        CategoryIconDef(id: "Wrench", label: "Mantenimiento", symbol: "wrench.and.screwdriver"),
        CategoryIconDef(id: "Home", label: "Hogar", symbol: "house"),
        CategoryIconDef(id: "HeartPulse", label: "Salud", symbol: "waveform.path.ecg"),
        CategoryIconDef(id: "Dumbbell", label: "Gimnasio", symbol: "dumbbell"),
        CategoryIconDef(id: "GraduationCap", label: "Educación", symbol: "graduationcap"),
        CategoryIconDef(id: "Plane", label: "Viajes", symbol: "airplane"),
        CategoryIconDef(id: "Gamepad2", label: "Ocio", symbol: "gamecontroller"),
        CategoryIconDef(id: "Tv", label: "Entretenimiento", symbol: "tv"),
        CategoryIconDef(id: "Smartphone", label: "Móvil", symbol: "iphone"),
        CategoryIconDef(id: "Wifi", label: "Internet", symbol: "wifi"),
        CategoryIconDef(id: "Zap", label: "Electricidad", symbol: "bolt"),
        CategoryIconDef(id: "Droplets", label: "Agua", symbol: "drop"),
        CategoryIconDef(id: "Flame", label: "Gas", symbol: "flame"),
        CategoryIconDef(id: "Shirt", label: "Ropa", symbol: "tshirt"),
        CategoryIconDef(id: "PawPrint", label: "Mascotas", symbol: "pawprint"),
        CategoryIconDef(id: "Gift", label: "Regalos", symbol: "gift"),
        CategoryIconDef(id: "PiggyBank", label: "Ahorro", symbol: "dollarsign.circle"),
        CategoryIconDef(id: "Landmark", label: "Banca", symbol: "building.columns"),
        CategoryIconDef(id: "Receipt", label: "Impuestos", symbol: "doc.text"),
        CategoryIconDef(id: "Percent", label: "Intereses", symbol: "percent"),
        CategoryIconDef(id: "ShieldCheck", label: "Seguros", symbol: "checkmark.shield"),
        CategoryIconDef(id: "Briefcase", label: "Trabajo", symbol: "briefcase"),
        CategoryIconDef(id: "Laptop", label: "Freelance", symbol: "laptopcomputer"),
        CategoryIconDef(id: "TrendingUp", label: "Inversión", symbol: "chart.line.uptrend.xyaxis"),
        CategoryIconDef(id: "RotateCcw", label: "Reembolso", symbol: "arrow.counterclockwise"),
        CategoryIconDef(id: "Baby", label: "Bebé", symbol: "face.smiling"),
        CategoryIconDef(id: "Sparkles", label: "Otros", symbol: "sparkles"),
    ]

    static func symbol(for name: String?) -> String? {
        guard let name else { return nil }
        return all.first { $0.id == name }?.symbol
    }
}

struct CategoryGlyph: View {
    let name: String?

    var body: some View {
        if let symbol = CategoryIcons.symbol(for: name) {
            Image(systemName: symbol)
        } else if let name, !name.isEmpty {
            Text(name)
        } else {
            Image(systemName: "folder")
        }
    }
}

private struct CategoryRowItem: Identifiable {
    let category: FinanceCategory
    let depth: Int

    var id: String { category.id }
}

struct CategoriesView: View {
    @ObservedObject var store: FinanceStore

    @State private var showNew = false
    @State private var editing: FinanceCategory?
    @State private var reordering = false

    private func siblingIds(_ category: FinanceCategory) -> [String] {
        if let pid = category.parentCategoryId, let parent = store.categories.first(where: { $0.id == pid }) {
            return parent.children.map(\.id)
        }
        let kind = CategoryKind(rawValue: category.type ?? "expense") ?? .expense
        return CategoryTree.roots(store.categoryTree, kind: kind).map(\.id)
    }

    var body: some View {
        SheetContainer(title: "Categorías", headless: true) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Categorías").pageTitleStyle(\.title2)
                        Text("Organiza tus gastos, ingresos y movimientos")
                            .hubFont(\.footnote)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 0)
                    addButton
                }
                HStack {
                    Spacer()
                    SoftChip(title: reordering ? "Listo" : "Reordenar", systemImage: "arrow.up.arrow.down", selected: reordering) {
                        withAnimation(.easeInOut(duration: 0.25)) { reordering.toggle() }
                    }
                }
                ForEach(CategoryKind.allCases) { kind in
                    section(kind)
                }
            }
        }
        .refreshable { await store.loadReference() }
        .sheet(isPresented: $showNew) { CategoryFormSheet(store: store, editing: nil) }
        .sheet(item: $editing) { category in CategoryFormSheet(store: store, editing: category) }
    }

    private var addButton: some View {
        Button {
            Haptics.tap()
            showNew = true
        } label: {
            Image(systemName: "plus")
                .hubFont(\.body, weight: .light)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Nueva categoría")
    }

    private func rows(_ nodes: [FinanceCategory], depth: Int) -> [CategoryRowItem] {
        nodes.flatMap { node in
            [CategoryRowItem(category: node, depth: depth)] + rows(node.children, depth: depth + 1)
        }
    }

    @ViewBuilder
    private func section(_ kind: CategoryKind) -> some View {
        let items = rows(CategoryTree.roots(store.categoryTree, kind: kind), depth: 0)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(kind.sectionTitle).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text("\(items.count)").font(.caption).foregroundStyle(Palette.textSecondary)
                }
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 4) {
                            Button { editing = item.category } label: { row(item) }
                                .buttonStyle(.plain)
                                .disabled(reordering)
                            if reordering {
                                let ids = siblingIds(item.category)
                                let position = ids.firstIndex(of: item.category.id) ?? 0
                                moveButton("chevron.up", enabled: position > 0) { move(item.category, ids, -1) }
                                moveButton("chevron.down", enabled: position < ids.count - 1) { move(item.category, ids, 1) }
                            }
                        }
                        if index < items.count - 1 { Hairline().padding(.leading, 52 + CGFloat(item.depth) * 18) }
                    }
                }
                .padding(.horizontal, 14)
                .glassCard(radius: 22)
            }
        }
    }

    private func moveButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .hubFont(\.footnote, weight: .light)
                .foregroundStyle(enabled ? Palette.textSecondary : Palette.textTertiary.opacity(0.4))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func move(_ category: FinanceCategory, _ ids: [String], _ delta: Int) {
        Task { await store.moveCategory(category.id, among: ids, by: delta) }
    }

    private func row(_ item: CategoryRowItem) -> some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: CGFloat(item.depth) * 18, height: 1)
            CategoryGlyph(name: item.category.icon)
                .hubFont(\.subhead, weight: .light)
                .frame(width: 32, height: 32)
                .foregroundStyle(Palette.textSecondary)
                .background(Circle().fill(Palette.soft))
            Text(item.category.name).font(.subheadline).lineLimit(1)
            Spacer()
            Image(systemName: "chevron.right").hubFont(\.caption, weight: .light).foregroundStyle(Palette.textTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct CategoryFormSheet: View {
    @ObservedObject var store: FinanceStore
    let editing: FinanceCategory?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var kind: CategoryKind
    @State private var parentId: String
    @State private var icon: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false
    @State private var pickingParent = false

    init(store: FinanceStore, editing: FinanceCategory?) {
        self.store = store
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _kind = State(initialValue: CategoryKind(rawValue: editing?.type ?? "expense") ?? .expense)
        _parentId = State(initialValue: editing?.parentCategoryId ?? "")
        _icon = State(initialValue: editing?.icon ?? "")
    }

    private var parents: [FinanceCategory] {
        CategoryTree.parentOptions(for: editing, kind: kind, in: store.categoryTree)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !isSaving
    }

    private var parentLabel: String? {
        parentId.isEmpty ? nil : store.categoryName(parentId)
    }

    var body: some View {
        FormSheet {
            UnderlineField(placeholder: "Nombre", text: $name)
            HStack(spacing: 6) {
                ForEach(CategoryKind.allCases) { item in
                    ChipChoice(title: item.label, active: kind == item) { kind = item }
                }
            }
            .frame(maxWidth: 330)
            VStack(spacing: 0) {
                Hairline()
                FieldRow(symbol: "folder") {
                    PickerButton(placeholder: "Sin categoría padre", value: parentLabel) { pickingParent = true }
                }
            }
            .padding(.horizontal, 12)
            VStack(spacing: 10) {
                CaptionLabel(text: "Icono")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 10)], spacing: 10) {
                    iconButton(id: "", symbol: "folder", label: "Sin icono")
                    ForEach(CategoryIcons.all) { def in
                        iconButton(id: def.id, symbol: def.symbol, label: def.label)
                    }
                }
            }
            FormError(message: errorMessage)
            HStack(spacing: 16) {
                if editing != nil {
                    RoundButton(symbol: "trash", label: "Eliminar categoría", danger: true) { confirmDelete = true }
                }
                RoundButton(symbol: "checkmark", label: "Guardar", disabled: !canSave, saving: isSaving, action: save)
            }
            .padding(.top, 4)
        }
        .onChange(of: kind) { _ in parentId = "" }
        .sheet(isPresented: $pickingParent) {
            GridPickerSheet(
                sections: [
                    GridPickerSection(
                        id: "parents",
                        title: nil,
                        items: [GridPickerItem(id: "", label: "Sin categoría padre", icon: .symbol("nosign"))]
                            + parents.map { GridPickerItem(id: $0.id, label: store.categoryLabel($0), icon: .category($0.icon)) }
                    ),
                ],
                selected: parentId,
                compact: true
            ) { parentId = $0 }
        }
        .confirmationDialog("¿Eliminar esta categoría?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive, action: remove)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Sus subcategorías pasarán a ser categorías raíz.")
        }
    }

    private func iconButton(id: String, symbol: String, label: String) -> some View {
        Button { icon = id } label: {
            Image(systemName: symbol)
                .hubFont(\.headline, weight: .light)
                .frame(width: 44, height: 44)
                .foregroundStyle(icon == id ? Palette.onAccentFill : Palette.textSecondary)
                .background(Circle().fill(icon == id ? Palette.accentFill : Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let parent: String? = parentId.isEmpty ? nil : parentId
        let iconValue: String? = icon.isEmpty ? nil : icon
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                if let editing {
                    try await store.client.updateCategory(
                        id: editing.id,
                        changes: CategoryChanges(name: trimmed, parentCategoryId: parent, icon: iconValue, type: kind.rawValue)
                    )
                } else {
                    try await store.client.createCategory(
                        NewCategory(name: trimmed, parentCategoryId: parent, icon: iconValue, type: kind.rawValue)
                    )
                }
                store.didMutate()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo guardar."
            }
        }
    }

    private func remove() {
        guard let editing else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.client.deleteCategory(id: editing.id)
                store.didMutate()
                dismiss()
            } catch let error as FinanceError {
                errorMessage = error.errorDescription
            } catch {
                errorMessage = "No se pudo eliminar."
            }
        }
    }
}
#endif
