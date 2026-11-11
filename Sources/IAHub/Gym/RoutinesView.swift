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
    @Environment(\.financeWide) private var wide
    let repository: GymRepository
    let onClose: () -> Void

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 14), count: wide ? 2 : 1)
    }

    init(repository: GymRepository, onClose: @escaping () -> Void) {
        _model = StateObject(wrappedValue: RoutinesModel(repository: repository))
        self.repository = repository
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
                        if !model.loaded {
                            SkeletonCard(height: 110)
                            SkeletonCard(height: 110)
                        }
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(Array(model.routines.enumerated()), id: \.element.id) { index, routine in
                                NavigationLink(destination: RoutineDetailView(routine: routine, repository: repository)) {
                                    RoutineRow(routine: routine)
                                }
                                .buttonStyle(.plain)
                                .staggerIn(index)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                    .pageColumn()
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
                Text(routine.name).font(Typeface.serif(20, weight: .semibold))
                Text("\(routine.exerciseCount) ejercicios · \(routine.totalSets) series")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                WeekdayChips(weekdays: routine.weekdays)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .light)).foregroundStyle(Palette.textTertiary)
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
                    .foregroundStyle(on ? GymStyle.onFill : Palette.textTertiary)
                    .background(Circle().fill(on ? GymStyle.fill : Palette.soft))
            }
        }
    }
}

struct RoutineDetailView: View {
    let routine: Routine
    let repository: GymRepository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.financeWide) private var wide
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
                                .glassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Volver")
                        Text(routine.name).pageTitleStyle(wide ? 32 : 26)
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
                                    Text("\(GymText.kg(kg)) kg")
                                        .font(.footnote.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundStyle(Palette.textSecondary)
                                }
                            }
                            .padding(.vertical, 12)
                            if index < routine.exercises.count - 1 { Hairline() }
                        }
                    }
                    .padding(.horizontal, 18)
                    .glassCard()

                    Button { showStart = true } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play").font(.system(size: 14, weight: .light))
                            Text("Iniciar entrenamiento").font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(GymStyle.onFill)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(GymStyle.fill))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .pageColumn()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showStart) {
            GymLiveView(routine: routine, repository: repository) { showStart = false }
        }
    }
}
#endif
