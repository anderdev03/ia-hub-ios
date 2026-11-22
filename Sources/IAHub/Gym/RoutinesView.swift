#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit

private let shortWeekdays = ["L", "M", "X", "J", "V", "S", "D"]

@MainActor
final class RoutinesModel: ObservableObject {
    @Published private(set) var routines: [Routine] = []
    @Published private(set) var loaded = false
    @Published private(set) var failed = false

    private let repository: GymRepository

    init(repository: GymRepository) {
        self.repository = repository
    }

    func load() async {
        do {
            routines = try await repository.routines()
            failed = false
        } catch {
            if routines.isEmpty { failed = true }
        }
        loaded = true
    }
}

struct RoutinesView: View {
    @StateObject private var model: RoutinesModel
    @Environment(\.financeWide) private var wide
    @State private var creating = false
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
                        if model.failed && model.routines.isEmpty {
                            Text("No se pudieron cargar las rutinas.").font(.subheadline).padding(20).glassCard()
                        } else if model.loaded && model.routines.isEmpty {
                            Text("Todavía no hay rutinas.").font(.subheadline).foregroundStyle(Palette.textSecondary)
                        }
                        Button {
                            Haptics.tap()
                            creating = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus").font(.system(size: 13, weight: .light))
                                Text("Nueva rutina").font(.system(size: 14, weight: .medium))
                            }
                            .foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Palette.soft))
                        }
                        .buttonStyle(.plain)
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
                .refreshable { await model.load() }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await model.load() }
        .onAppear { Task { await model.load() } }
        .sheet(isPresented: $creating) {
            RoutineEditSheet(routine: Routine(id: UUID().uuidString, name: "", weekdays: [], exercises: []), isNew: true) { saved, _ in
                Task {
                    try? await repository.saveRoutine(saved)
                    await model.load()
                }
                creating = false
            }
        }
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
    @State private var routine: Routine
    let repository: GymRepository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.financeWide) private var wide
    @State private var editing = false
    @State private var adding = false
    @State private var editingLine: RoutineExercise?
    @State private var busy = false
    @State private var saveError = false
    @State private var resumeCandidate: ActiveSession?
    @State private var liveSource: LiveSource?

    init(routine: Routine, repository: GymRepository) {
        _routine = State(initialValue: routine)
        self.repository = repository
    }

    private func begin() async {
        if let active = try? await repository.activeSession() {
            resumeCandidate = active
        } else {
            liveSource = .routine(routine)
        }
    }

    private func save() {
        let value = routine
        busy = true
        Task {
            do {
                let saved = try await repository.saveRoutine(value)
                withAnimation(.easeInOut(duration: 0.2)) { routine = saved }
                saveError = false
            } catch {
                saveError = true
            }
            busy = false
        }
    }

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
                        Text(routine.name).pageTitleStyle(size: wide ? 32 : 26).lineLimit(1)
                        Spacer()
                        Button { editing = true } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 15, weight: .light))
                                .foregroundStyle(Palette.textSecondary)
                                .frame(width: 40, height: 40)
                                .glassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Editar rutina")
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
                        if routine.exercises.isEmpty {
                            Text("Esta rutina aún no tiene ejercicios.")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 18)
                        }
                        ForEach(Array(routine.exercises.enumerated()), id: \.element.id) { index, line in
                            lineRow(index, line)
                            if index < routine.exercises.count - 1 { Hairline() }
                        }
                    }
                    .padding(.horizontal, 18)
                    .glassCard()
                    .animation(.easeInOut(duration: 0.25), value: routine.exercises.map(\.id))

                    Button { adding = true } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 13, weight: .light))
                            Text("Añadir ejercicio").font(.system(size: 14, weight: .medium))
                        }
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Palette.soft))
                    }
                    .buttonStyle(.plain)

                    Button { Task { await begin() } } label: {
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
                    .disabled(routine.exercises.isEmpty)
                    .opacity(routine.exercises.isEmpty ? 0.4 : 1)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .pageColumn()
                .disabled(busy)
                .opacity(busy ? 0.6 : 1)
                .animation(.easeInOut(duration: 0.15), value: busy)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .bottom) {
            if saveError {
                Text("No se pudo guardar. Revisa la conexión.")
                    .font(.system(size: 12))
                    .foregroundStyle(FinanceStyle.expense)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .padding(.bottom, 20)
                    .onTapGesture { saveError = false }
            }
        }
        .fullScreenCover(item: $liveSource) { source in
            GymLiveView(source: source, repository: repository) { liveSource = nil }
        }
        .confirmationDialog("Hay un entrenamiento en curso", isPresented: Binding(get: { resumeCandidate != nil }, set: { if !$0 { resumeCandidate = nil } }), titleVisibility: .visible) {
            if let active = resumeCandidate {
                Button("Continuar \(active.routineName ?? "entrenamiento")") { liveSource = .resume(active.id) }
                Button("Empezar uno nuevo", role: .destructive) {
                    Task {
                        try? await repository.discardSession(id: active.id)
                        liveSource = .routine(routine)
                    }
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Si empiezas uno nuevo, el anterior se descarta.")
        }
        .sheet(isPresented: $editing) {
            RoutineEditSheet(routine: routine, isNew: false) { saved, delete in
                editing = false
                if delete {
                    Task { try? await repository.deleteRoutine(id: routine.id) }
                    dismiss()
                } else {
                    routine.name = saved.name
                    routine.weekdays = saved.weekdays
                    save()
                }
            }
        }
        .sheet(isPresented: $adding) {
            GymExercisePicker(repository: repository) { exercise in
                routine.addExercise(exercise, lineId: UUID().uuidString)
                save()
                adding = false
            }
        }
        .sheet(item: $editingLine) { line in
            LineEditSheet(line: line) { sets, reps, rest in
                routine.updateLine(lineId: line.id, sets: sets, reps: reps, restSeconds: rest)
                save()
                editingLine = nil
            }
        }
    }

    private func lineRow(_ index: Int, _ line: RoutineExercise) -> some View {
        HStack(spacing: 12) {
            ExerciseImageView(urls: line.exercise.imageUrls, muscles: line.exercise.primaryMuscles, category: line.exercise.category, thumb: true)
                .frame(width: 52, height: 52)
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
            Menu {
                Button("Series y repeticiones") { editingLine = line }
                if index > 0 {
                    Button("Subir") { withAnimation { routine.moveExercise(from: index, to: index - 1) }; save() }
                }
                if index < routine.exercises.count - 1 {
                    Button("Bajar") { withAnimation { routine.moveExercise(from: index, to: index + 1) }; save() }
                }
                Button("Quitar de la rutina", role: .destructive) {
                    withAnimation { routine.removeExercise(lineId: line.id) }
                    save()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Palette.textTertiary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 10)
    }
}

struct RoutineEditSheet: View {
    @State private var draft: Routine
    let isNew: Bool
    let onSave: (Routine, Bool) -> Void

    private let names = ["L", "M", "X", "J", "V", "S", "D"]

    init(routine: Routine, isNew: Bool, onSave: @escaping (Routine, Bool) -> Void) {
        _draft = State(initialValue: routine)
        self.isNew = isNew
        self.onSave = onSave
    }

    var body: some View {
        FormSheet {
            UnderlineField(placeholder: "Nombre de la rutina", text: $draft.name)
            VStack(spacing: 10) {
                CaptionLabel(text: "Días")
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { day in
                        let on = draft.weekdays.contains(day)
                        Button {
                            Haptics.selection()
                            withAnimation(.easeInOut(duration: 0.15)) { draft.toggleWeekday(day) }
                        } label: {
                            Text(names[day])
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(on ? GymStyle.onFill : Palette.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Circle().fill(on ? GymStyle.fill : Palette.soft))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 16) {
                if !isNew {
                    RoundButton(symbol: "trash", label: "Eliminar rutina", danger: true) { onSave(draft, true) }
                }
                RoundButton(label: "Guardar", disabled: draft.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                    draft.name = draft.name.trimmingCharacters(in: .whitespaces)
                    onSave(draft, false)
                }
            }
        }
    }
}

struct LineEditSheet: View {
    let line: RoutineExercise
    let onSave: (Int, Int, Int) -> Void

    @State private var sets: Int
    @State private var reps: Int
    @State private var rest: Int

    init(line: RoutineExercise, onSave: @escaping (Int, Int, Int) -> Void) {
        self.line = line
        self.onSave = onSave
        _sets = State(initialValue: line.sets)
        _reps = State(initialValue: line.reps)
        _rest = State(initialValue: line.restSeconds)
    }

    var body: some View {
        FormSheet {
            Text(line.exercise.name).font(Typeface.serif(20, weight: .semibold)).multilineTextAlignment(.center)
            VStack(spacing: 4) {
                stepper("Series", value: $sets, step: 1, range: 1...20, suffix: "")
                Hairline()
                stepper("Repeticiones", value: $reps, step: 1, range: 1...100, suffix: "")
                Hairline()
                stepper("Descanso", value: $rest, step: 15, range: 0...600, suffix: " s")
            }
            RoundButton(label: "Guardar") { onSave(sets, reps, rest) }
        }
    }

    private func stepper(_ title: String, value: Binding<Int>, step: Int, range: ClosedRange<Int>, suffix: String) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 14)).foregroundStyle(Palette.textSecondary)
            Spacer()
            roundStep("minus") { value.wrappedValue = max(range.lowerBound, value.wrappedValue - step) }
            Text("\(value.wrappedValue)\(suffix)")
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .frame(minWidth: 56)
            roundStep("plus") { value.wrappedValue = min(range.upperBound, value.wrappedValue + step) }
        }
        .padding(.vertical, 8)
    }

    private func roundStep(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
    }
}
#endif
