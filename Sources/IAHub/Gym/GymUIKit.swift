#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import GymKit

struct GymStatLine: View {
    let items: [StatText]
    var trailing: String?

    var body: some View {
        FlowLayout {
            ForEach(items) { item in
                HStack(spacing: 6) {
                    if let symbol = item.symbol {
                        Image(systemName: symbol)
                            .hubFont(\.caption, weight: .light)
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
        .hubFont(\.footnote, digits: true)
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
                Text(range.label).hubFont(\.footnote, weight: .medium)
                Image(systemName: "chevron.down").hubFont(\.micro, weight: .semibold)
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
                                .hubFont(\.callout, weight: item == range ? .semibold : .regular)
                                .foregroundStyle(item == range ? Palette.accent : Palette.textPrimary)
                            Spacer()
                            if item == range {
                                Image(systemName: "checkmark").hubFont(\.subhead, weight: .medium).foregroundStyle(Palette.accent)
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
