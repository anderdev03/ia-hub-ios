#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit

enum GymStyle {
    static let accent = Color(red: 0.96, green: 0.56, blue: 0.22)
    static let done = Color(red: 0.20, green: 0.70, blue: 0.45)
    static let skipped = Palette.textSecondary
}

struct GymRoot: View {
    let webURL: URL
    let onClose: () -> Void

    private let repository: GymRepository = MockGymRepository()
    @State private var showWeb = false

    var body: some View {
        TabView {
            GymHomeView(repository: repository, onClose: onClose, onOpenWeb: { showWeb = true })
                .tabItem { Label("Inicio", systemImage: "house") }
            RoutinesView(repository: repository, onClose: onClose)
                .tabItem { Label("Rutinas", systemImage: "list.bullet.rectangle") }
            GymPlaceholder(title: "Entrenar", icon: "figure.strengthtraining.traditional", onClose: onClose, onOpenWeb: { showWeb = true })
                .tabItem { Label("Entrenar", systemImage: "figure.strengthtraining.traditional") }
            GymPlaceholder(title: "Progreso", icon: "chart.line.uptrend.xyaxis", onClose: onClose, onOpenWeb: { showWeb = true })
                .tabItem { Label("Progreso", systemImage: "chart.line.uptrend.xyaxis") }
        }
        .tint(GymStyle.accent)
        .fullScreenCover(isPresented: $showWeb) {
            WebScreen(title: "Gym", url: webURL) { showWeb = false }
        }
    }
}

struct GymHeader: View {
    let title: String
    let subtitle: String?
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .light))
                    .frame(width: 40, height: 40)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Volver al hub")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 22, weight: .bold))
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(Palette.textSecondary)
                }
            }
            Spacer()
            Text("EJEMPLO")
                .font(.caption2.weight(.bold))
                .tracking(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(GymStyle.accent)
                .glassCapsule()
        }
        .padding(.top, 8)
    }
}

struct GymPlaceholder: View {
    let title: String
    let icon: String
    let onClose: () -> Void
    let onOpenWeb: () -> Void

    var body: some View {
        ZStack {
            FinanceBackground()
            VStack(alignment: .leading, spacing: 24) {
                GymHeader(title: title, subtitle: nil, onClose: onClose)
                Spacer()
                VStack(spacing: 14) {
                    Image(systemName: icon).font(.system(size: 40, weight: .light)).foregroundStyle(GymStyle.accent)
                    Text("Próximamente en nativo").font(.headline)
                    Text("Mientras tanto puedes usar la versión web.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                    Button("Abrir versión web", action: onOpenWeb)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .glassCapsule()
                }
                .frame(maxWidth: .infinity)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: 640)
        }
    }
}
#endif
