#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit

struct GymFlow: Layout {
    var hSpacing: CGFloat = 20
    var vSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += rowHeight + vSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width + hSpacing
            maxX = max(maxX, x - hSpacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width == nil ? maxX : min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += rowHeight + vSpacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + hSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct GymStatLine: View {
    let items: [StatText]
    var trailing: String?

    var body: some View {
        GymFlow {
            ForEach(items) { item in
                HStack(spacing: 6) {
                    if let symbol = item.symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 12, weight: .light))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    if let label = item.label { Text(label) }
                    Text(item.value).fontWeight(.semibold).foregroundStyle(Palette.textPrimary)
                    if let suffix = item.suffix { Text(suffix) }
                }
            }
            if let trailing {
                Text(trailing).foregroundStyle(Palette.textTertiary)
            }
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FlatList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let row: (Item) -> Row

    init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.row = row
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                if index < items.count - 1 { Hairline() }
            }
        }
    }
}

struct EmptyNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GymRangeMenu: View {
    @Binding var range: GymRange
    @State private var open = false

    var body: some View {
        Button {
            Haptics.tap()
            open = true
        } label: {
            HStack(spacing: 6) {
                Text(range.label).font(.system(size: 13, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(Palette.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .glassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rango de fechas: \(range.label)")
        .sheet(isPresented: $open) {
            GymRangeSheet(range: $range)
        }
    }
}

private struct GymRangeSheet: View {
    @Binding var range: GymRange
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FormSheet {
            CaptionLabel(text: "Rango de fechas")
            VStack(spacing: 0) {
                ForEach(Array(GymRange.allCases.enumerated()), id: \.element.id) { index, item in
                    Button {
                        Haptics.selection()
                        range = item
                        dismiss()
                    } label: {
                        HStack {
                            Text(item.label)
                                .font(.system(size: 16, weight: item == range ? .semibold : .regular))
                                .foregroundStyle(item == range ? Palette.accent : Palette.textPrimary)
                            Spacer()
                            if item == range {
                                Image(systemName: "checkmark").font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.accent)
                            }
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < GymRange.allCases.count - 1 { Hairline() }
                }
            }
        }
    }
}

struct GymRangeInline: View {
    @Binding var range: GymRange

    var body: some View {
        HStack(spacing: 18) {
            ForEach(GymRange.allCases) { item in
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.18)) { range = item }
                } label: {
                    DotTab(title: item.label, selected: item == range, flexible: false)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct GymTabRow<Value: Hashable & Identifiable>: View {
    let items: [Value]
    let title: (Value) -> String
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(items) { item in
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.18)) { selection = item }
                    } label: {
                        DotTab(title: title(item), selected: item == selection, flexible: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

struct GymPage<Head: View, Content: View>: View {
    let title: String
    let onClose: () -> Void
    let refresh: () async -> Void
    var range: Binding<GymRange>?
    let head: Head
    let content: Content

    @Environment(\.financeWide) private var wide

    init(
        title: String,
        onClose: @escaping () -> Void,
        refresh: @escaping () async -> Void,
        range: Binding<GymRange>? = nil,
        @ViewBuilder head: () -> Head,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.onClose = onClose
        self.refresh = refresh
        self.range = range
        self.head = head()
        self.content = content()
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            GymHeader(title: title, subtitle: nil, onClose: onClose) {
                                if let range {
                                    if wide {
                                        GymRangeInline(range: range)
                                    } else {
                                        GymRangeMenu(range: range)
                                    }
                                }
                            }
                        }
                        head
                    }
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .pageColumn()
            }
            .refreshable { await refresh() }
        }
    }
}

extension GymPage where Head == EmptyView {
    init(
        title: String,
        onClose: @escaping () -> Void,
        refresh: @escaping () async -> Void,
        range: Binding<GymRange>? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, onClose: onClose, refresh: refresh, range: range, head: { EmptyView() }, content: content)
    }
}
#endif
