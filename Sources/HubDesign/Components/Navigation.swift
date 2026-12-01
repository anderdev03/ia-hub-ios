#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct HubNavItem: Identifiable {
    public let id: Int
    public let title: String
    public let symbol: String
    public var action: (() -> Void)?

    public init(id: Int, title: String, symbol: String, action: (() -> Void)? = nil) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.action = action
    }
}

public struct HubFooterAction: Identifiable {
    public let symbol: String
    public let label: String
    public let action: () -> Void

    public var id: String { label }

    public init(symbol: String, label: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }
}

public struct HubSidebar<Accessory: View>: View {
    let app: String
    let version: String
    let items: [HubNavItem]
    @Binding var selection: Int
    let footer: [HubFooterAction]
    let accessory: Accessory

    public init(
        app: String,
        version: String,
        items: [HubNavItem],
        selection: Binding<Int>,
        footer: [HubFooterAction],
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.app = app
        self.version = version
        self.items = items
        self._selection = selection
        self.footer = footer
        self.accessory = accessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark(size: \.callout, app: app)
                .padding(.horizontal, 14)
                .frame(height: 50, alignment: .leading)
            Hairline()
            VStack(spacing: 2) {
                ForEach(items) { item in row(item) }
            }
            .padding(8)
            Spacer(minLength: 0)
            accessory
            Hairline()
            HStack(spacing: 4) {
                Text("v" + version)
                    .hubFont(\.micro, weight: .medium, digits: true)
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.leading, 6)
                Spacer(minLength: 0)
                ForEach(footer) { button in footerButton(button) }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .frame(width: 208)
        .frame(maxHeight: .infinity)
        .glassCard(radius: 22)
        .animation(.easeInOut(duration: 0.18), value: selection)
    }

    private func footerButton(_ button: HubFooterAction) -> some View {
        Button(action: button.action) {
            Image(systemName: button.symbol)
                .hubFont(\.subhead, weight: .light)
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(button.label)
    }

    private func row(_ item: HubNavItem) -> some View {
        let active = selection == item.id
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.sm, style: .continuous)
        return Button {
            if let action = item.action {
                action()
            } else {
                withAnimation(.easeInOut(duration: 0.18)) { selection = item.id }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .hubFont(\.subhead, weight: .light)
                    .frame(width: 18)
                Text(item.title)
                    .hubFont(\.footnote, weight: .medium)
                Spacer(minLength: 0)
            }
            .foregroundStyle(active ? Palette.liquid : Palette.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(shape.fill(active ? Palette.liquid.opacity(0.14) : Color.clear))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

extension HubSidebar where Accessory == EmptyView {
    public init(
        app: String,
        version: String,
        items: [HubNavItem],
        selection: Binding<Int>,
        footer: [HubFooterAction]
    ) {
        self.init(app: app, version: version, items: items, selection: selection, footer: footer) { EmptyView() }
    }
}

public struct HubTabView<Page: View>: View {
    @Binding var selection: Int
    let items: [HubNavItem]
    let page: (Int) -> Page

    public init(selection: Binding<Int>, items: [HubNavItem], @ViewBuilder page: @escaping (Int) -> Page) {
        self._selection = selection
        self.items = items
        self.page = page
    }

    public var body: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: $selection) {
                ForEach(items) { item in
                    Tab(value: item.id) { page(item.id) } label: { Label(thin: item.title, symbol: item.symbol) }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .nativeTabBar()
            .environment(\.symbolVariants, .none)
        } else {
            TabView(selection: $selection) {
                ForEach(items) { item in
                    page(item.id)
                        .tabItem { Label(thin: item.title, symbol: item.symbol) }
                        .tag(item.id)
                }
            }
            .environment(\.symbolVariants, .none)
        }
    }
}

public struct HubPageStack<Page: View>: View {
    let selection: Int
    let ids: [Int]
    let page: (Int) -> Page

    @State private var visited: Set<Int>

    public init(selection: Int, ids: [Int], @ViewBuilder page: @escaping (Int) -> Page) {
        self.selection = selection
        self.ids = ids
        self.page = page
        _visited = State(initialValue: [selection])
    }

    public var body: some View {
        ZStack {
            ForEach(ids, id: \.self) { id in
                if visited.contains(id) || id == selection {
                    page(id)
                        .opacity(selection == id ? 1 : 0)
                        .allowsHitTesting(selection == id)
                        .accessibilityHidden(selection != id)
                        .zIndex(selection == id ? 1 : 0)
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: selection)
        .onChange(of: selection) { value in visited.insert(value) }
    }
}
#endif
