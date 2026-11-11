#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit

private let shortWeekdays = ["L", "M", "X", "J", "V", "S", "D"]

@MainActor
final class RoutinesModel: ObservableObject {
    @Published private(set) var routines: [Routine] = []
    @Published private(set) var loaded = false

    private let repository: GymRepository

    init(repository: GymRepository) {
        self.repository = repository
    }

    func load() async {
        routines = (try? await repository.routines()) ?? []
        loaded = true
    }
}

struct RoutinesView: View {
    @StateObject private var model: RoutinesModel
    let onClose: () -> Void

    init(repository: GymRepository, onClose: @escaping () -> Void) {
        _model = StateObject(wrappedValue: RoutinesModel(repository: repository))
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            ZStack {
                FinanceBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        GymHeader(title: "Rutinas", subtitle: nil, onClose: onClose)
                        if model.loaded && model.routines.isEmpty {
                            Text("Todavía no hay rutinas.").font(.subheadline).foregroundStyle(Palette.textSecondary)
                        }
                        ForEach(model.routines) { routine in
                            NavigationLink(destination: RoutineDetailView(routine: routine)) {
                                RoutineRow(routine: routine)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await model.load() }
    }
}

struct RoutineRow: View {
    let routine: Routine

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(routine.name).font(.system(size: 18, weight: .semibold))
                Text("\(routine.exerciseCount) ejercicios · \(routine.totalSets) series")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                WeekdayChips(weekdays: routine.weekdays)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .light)).foregroundStyle(Palette.textTertiary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

struct WeekdayChips: View {
    let weekdays: [Int]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { index in
                let on = weekdays.contains(index)
                Text(shortWeekdays[index])
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(on ? Palette.onAccent : Palette.textSecondary)
                    .background(Circle().fill(on ? GymStyle.accent : Palette.soft))
            }
        }
    }
}

struct RoutineDetailView: View {
    let routine: Routine
    @Environment(\.dismiss) private var dismiss
    @State private var showStart = false

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .light))
                                .frame(width: 40, height: 40)
                                .glassCapsule()
                        }
                        .buttonStyle(.plain)
                        Text(routine.name).font(.system(size: 22, weight: .bold))
                        Spacer()
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 12) {
                        WeekdayChips(weekdays: routine.weekdays)
                        Text("\(routine.exerciseCount) ejercicios · \(routine.totalSets) series")
                            .font(.footnote)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard()

                    VStack(spacing: 0) {
                        ForEach(Array(routine.exercises.enumerated()), id: \.element.id) { index, line in
                            HStack(spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Palette.soft))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(line.exercise.name).font(.subheadline.weight(.medium))
                                    Text("\(line.sets) × \(line.reps) · descanso \(line.restSeconds)s")
                                        .font(.caption)
                                        .foregroundStyle(Palette.textSecondary)
                                }
                                Spacer()
                                if let kg = line.lastWeightKg {
                                    Text("\(kg.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(kg)) : String(kg)) kg")
                                        .font(.footnote.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(GymStyle.accent)
                                }
                            }
                            .padding(.vertical, 12)
                            if index < routine.exercises.count - 1 { Hairline() }
                        }
                    }
                    .padding(.horizontal, 18)
                    .glassCard()

                    Button { showStart = true } label: {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("Iniciar entrenamiento").fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .glassCapsule()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(GymStyle.accent)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Sesión en vivo", isPresented: $showStart) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text("La sesión en vivo nativa llegará cuando esté la API de Gym. Por ahora son datos de ejemplo.")
        }
    }
}
#endif
