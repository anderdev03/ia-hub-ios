#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct FlowLayout: Layout {
    var hSpacing: CGFloat = 20
    var vSpacing: CGFloat = 4

    public init(hSpacing: CGFloat = 20, vSpacing: CGFloat = 4) {
        self.hSpacing = hSpacing
        self.vSpacing = vSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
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

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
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

public struct FlatList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let row: (Item) -> Row

    public init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.row = row
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                if index < items.count - 1 { Hairline() }
            }
        }
    }
}

public struct EmptyNote: View {
    let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct DotTabRow<Value: Hashable & Identifiable>: View {
    let items: [Value]
    let title: (Value) -> String
    @Binding var selection: Value

    public init(items: [Value], title: @escaping (Value) -> String, selection: Binding<Value>) {
        self.items = items
        self.title = title
        self._selection = selection
    }

    public var body: some View {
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
#endif
