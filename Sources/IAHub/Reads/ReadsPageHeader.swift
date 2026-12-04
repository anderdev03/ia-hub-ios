#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign

struct ReadsPageHeader<Trailing: View>: View {
    let title: String
    let onClose: (() -> Void)?
    let trailing: Trailing

    init(title: String, onClose: (() -> Void)?, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.onClose = onClose
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .hubFont(\.body, weight: .light)
                        .frame(width: 40, height: 40)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver al hub")
            }
            Text(title).pageTitleStyle().lineLimit(1)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.top, 8)
        .padding(.leading, onClose != nil ? ReadsLayout.windowControlsInset : 0)
    }
}

struct ReadsHeaderButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .hubFont(\.body, weight: .light)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 40, height: 40)
                .glassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
#endif
