#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import FinanceKit

struct SheetBackdrop: View {
    var body: some View {
        if #available(iOS 26.0, *) {
            Palette.bg1.opacity(0.88)
        } else {
            FinanceBackground()
        }
    }
}

struct SheetContainer<Content: View>: View {
    let title: String
    let headless: Bool
    let content: Content
    @Environment(\.dismiss) private var dismiss

    init(title: String, headless: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.headless = headless
        self.content = content()
    }

    var body: some View {
        if headless {
            ZStack {
                SheetBackdrop()
                ScrollView {
                    content
                        .padding(.horizontal, 16)
                        .padding(.top, 30)
                        .padding(.bottom, 30)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(Palette.textPrimary)
            .presentationDragIndicator(.visible)
        } else {
            titled
        }
    }

    private var titled: some View {
        NavigationStack {
            ZStack {
                SheetBackdrop()
                ScrollView {
                    content
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 30)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
        }
    }
}

struct CaptionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Palette.textTertiary)
    }
}

struct MonthBar: View {
    let title: String
    let canGoForward: Bool
    let onBack: () -> Void
    let onForward: () -> Void

    var body: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left").hubFont(\.subhead, weight: .light).foregroundStyle(Palette.textSecondary).frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            Spacer()
            Text(title).font(.subheadline.weight(.semibold))
            Spacer()
            Button(action: onForward) {
                Image(systemName: "chevron.right").hubFont(\.subhead, weight: .light).foregroundStyle(Palette.textSecondary).frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(!canGoForward)
            .opacity(canGoForward ? 1 : 0.35)
        }
        .padding(.horizontal, 6)
        .glassCapsule()
    }
}

struct SoftChip: View {
    let title: String
    var systemImage: String?
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).hubFont(\.caption2, weight: .light) }
                Text(title)
            }
            .font(.caption.weight(selected ? .semibold : .regular))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .foregroundStyle(selected ? Palette.accent : Palette.textSecondary)
            .background(Capsule().fill(selected ? Palette.accent.opacity(0.16) : Palette.soft))
        }
        .buttonStyle(.plain)
    }
}

struct ErrorLine: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message).font(.footnote).foregroundStyle(FinanceStyle.expense)
        }
    }
}

struct ProgressBar: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.soft)
                Capsule().fill(tint).frame(width: max(proxy.size.width * min(max(value, 0), 1), value > 0 ? 6 : 0))
            }
        }
        .frame(height: 7)
    }
}

enum BudgetStyle {
    static func color(_ level: BudgetLevel) -> Color {
        switch level {
        case .over: return FinanceStyle.expense
        case .warn: return FinanceStyle.property
        case .ok: return FinanceStyle.liquid
        }
    }
}

extension Binding where Value == Day {
    var asDate: Binding<Date> {
        Binding<Date>(get: { wrappedValue.date() }, set: { wrappedValue = Day(date: $0) })
    }
}
#endif
