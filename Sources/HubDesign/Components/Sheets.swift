#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct SheetBackdrop: View {
    public init() {}

    public var body: some View {
        if #available(iOS 26.0, *) {
            Palette.bg1.opacity(0.88)
        } else {
            HubBackground()
        }
    }
}

public struct SheetContainer<Content: View>: View {
    let title: String
    let headless: Bool
    let content: Content
    @Environment(\.dismiss) private var dismiss

    public init(title: String, headless: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.headless = headless
        self.content = content()
    }

    public var body: some View {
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

public struct CaptionLabel: View {
    let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Palette.textTertiary)
    }
}

public struct MonthBar: View {
    let title: String
    let canGoForward: Bool
    let onBack: () -> Void
    let onForward: () -> Void

    public init(title: String, canGoForward: Bool, onBack: @escaping () -> Void, onForward: @escaping () -> Void) {
        self.title = title
        self.canGoForward = canGoForward
        self.onBack = onBack
        self.onForward = onForward
    }

    public var body: some View {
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

public struct SoftChip: View {
    let title: String
    var systemImage: String?
    var selected = false
    let action: () -> Void

    public init(title: String, systemImage: String? = nil, selected: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.selected = selected
        self.action = action
    }

    public var body: some View {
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

public struct ErrorLine: View {
    let message: String?

    public init(message: String?) {
        self.message = message
    }

    public var body: some View {
        if let message {
            Text(message).font(.footnote).foregroundStyle(Palette.rose)
        }
    }
}

public struct ProgressBar: View {
    let value: Double
    let tint: Color

    public init(value: Double, tint: Color) {
        self.value = value
        self.tint = tint
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.soft)
                Capsule().fill(tint).frame(width: max(proxy.size.width * min(max(value, 0), 1), value > 0 ? 6 : 0))
            }
        }
        .frame(height: 7)
    }
}
#endif
