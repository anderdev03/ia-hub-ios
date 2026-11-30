#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit
import HubDesign

private enum PickerMode: Identifiable {
    case add
    case swap(String)

    var id: String {
        switch self {
        case .add: return "add"
        case .swap(let id): return "swap-" + id
        }
    }
}

enum LiveSource: Identifiable {
    case routine(Routine)
    case resume(String)

    var id: String {
        switch self {
        case .routine(let r): return "routine-" + r.id
        case .resume(let id): return "resume-" + id
        }
    }
}

struct GymLiveView: View {
    let source: LiveSource
    let repository: GymRepository
    let onClose: () -> Void

    @State private var snapshot: LiveSnapshot?
    @State private var failure: String?
    @AppStorage("finance.appearance") private var appearance = "dark"

    var body: some View {
        ZStack {
            FinanceBackground()
            if let snapshot {
                GymLiveSession(snapshot: snapshot, repository: repository, onClose: onClose)
            } else if let failure {
                VStack(spacing: 18) {
                    Text(failure).font(.subheadline).foregroundStyle(Palette.textSecondary).multilineTextAlignment(.center)
                    Button("Cerrar", action: onClose).font(.system(size: 14, weight: .medium))
                }
                .padding(32)
            } else {
                ProgressView().tint(Palette.accent)
            }
        }
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .task {
            guard snapshot == nil else { return }
            do {
                switch source {
                case .routine(let routine):
                    snapshot = try await repository.startSession(routineId: routine.id)
                case .resume(let id):
                    snapshot = try await repository.liveSnapshot(sessionId: id)
                }
            } catch {
                failure = "No se pudo iniciar el entrenamiento. Comprueba la conexión."
            }
        }
    }
}

struct GymLiveSession: View {
    let sessionId: String
    let repository: GymRepository
    let onClose: () -> Void

    @State private var live: LiveSession
    @State private var pending: Task<Void, Never>?
    @State private var flushTask: Task<Void, Never>?
    @State private var dirty: [String: (exerciseId: String, setId: String)] = [:]
    @State private var errorText: String?
    @State private var finishing = false
    @State private var rest: RestTimer?
    @State private var picker: PickerMode?
    @State private var confirmFinish = false
    @State private var confirmExit = false
    @State private var summary: LiveSummary?
    @AppStorage("finance.appearance") private var appearance = "dark"
    @Environment(\.financeWide) private var wide

    init(snapshot: LiveSnapshot, repository: GymRepository, onClose: @escaping () -> Void) {
        sessionId = snapshot.sessionId
        self.repository = repository
        self.onClose = onClose
        _live = State(initialValue: snapshot.session)
    }

    private func enqueue(_ work: @escaping () async -> Void) {
        let previous = pending
        pending = Task {
            await previous?.value
            await work()
        }
    }

    private func flush() async {
        let items = dirty
        dirty = [:]
        for (_, item) in items {
            guard let exercise = live.exercises.first(where: { $0.id == item.exerciseId }),
                  let set = exercise.sets.first(where: { $0.id == item.setId })
            else { continue }
            do {
                try await repository.saveSet(setId: set.id, weightKg: set.weightKg, reps: set.reps, completed: set.completed)
            } catch {
                errorText = "No se pudo guardar la serie."
            }
        }
    }

    private func markDirty(_ exerciseId: String, _ setId: String, immediate: Bool) {
        dirty[setId] = (exerciseId, setId)
        flushTask?.cancel()
        if immediate {
            enqueue { await flush() }
        } else {
            flushTask = Task {
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard !Task.isCancelled else { return }
                enqueue { await flush() }
            }
        }
    }

    private func structural(_ operation: @escaping () async throws -> Void) {
        enqueue {
            await flush()
            do {
                try await operation()
                let fresh = try await repository.liveSnapshot(sessionId: sessionId)
                withAnimation(.easeInOut(duration: 0.2)) { live = fresh.session }
            } catch {
                errorText = "No se pudo aplicar el cambio."
            }
        }
    }

    private func finish() {
        guard !finishing else { return }
        finishing = true
        Task {
            flushTask?.cancel()
            enqueue { await flush() }
            await pending?.value
            let result = live.summary(now: Date())
            do {
                try await repository.finishSession(id: sessionId, durationSeconds: result.durationSeconds)
                summary = result
            } catch {
                errorText = "No se pudo guardar el entrenamiento. Inténtalo de nuevo."
            }
            finishing = false
        }
    }

    private func discard() {
        Task {
            await pending?.value
            try? await repository.discardSession(id: sessionId)
            onClose()
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let errorText {
                        Text(errorText)
                            .font(Tokens.Typography.caption)
                            .foregroundStyle(FinanceStyle.expense)
                            .frame(maxWidth: .infinity)
                            .onTapGesture { self.errorText = nil }
                    }
                    progress
                    ForEach(live.exercises) { exercise in
                        exerciseCard(exercise)
                    }
                    Button { picker = .add } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: Tokens.FontSize.footnote, weight: .light))
                            Text("Añadir ejercicio").font(.system(size: 14, weight: .medium))
                        }
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Palette.soft))
                    }
                    .buttonStyle(.plain)
                    Color.clear.frame(height: rest == nil ? 20 : 90)
                }
                .padding(.horizontal, 16)
                .pageColumn(mobile: FinanceLayout.mobileColumn, web: 720)
            }
            .scrollDismissesKeyboard(.interactively)
            if let timer = rest {
                restDock(timer)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .environment(\.financeWide, wide)
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .animation(.easeInOut(duration: 0.25), value: rest != nil)
        .confirmationDialog("Terminar entrenamiento", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Terminar") { finish() }
            Button("Seguir", role: .cancel) {}
        } message: {
            Text(live.doneSets < live.totalSets ? "Te quedan \(live.totalSets - live.doneSets) series sin hacer." : "Has completado todas las series.")
        }
        .confirmationDialog("¿Salir y descartar?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Descartar entrenamiento", role: .destructive, action: discard)
            Button("Seguir", role: .cancel) {}
        }
        .sheet(item: $picker) { mode in
            GymExercisePicker(repository: repository) { exercise in
                switch mode {
                case .add: structural { try await repository.addSessionExercise(sessionId: sessionId, exerciseId: exercise.id) }
                case .swap(let id): structural { try await repository.swapSessionExercise(sessionExerciseId: id, exerciseId: exercise.id) }
                }
                picker = nil
            }
        }
        .sheet(item: $summary, onDismiss: onClose) { item in
            LiveSummarySheet(summary: item) { summary = nil }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { confirmExit = true } label: {
                Image(systemName: "xmark")
                    .font(.system(size: Tokens.FontSize.body, weight: .light))
                    .frame(width: 40, height: 40)
                    .glassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Salir")
            VStack(alignment: .leading, spacing: 2) {
                Text(live.routineName).pageTitleStyle(size: 26).lineLimit(1)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(LiveSession.clock(live.elapsed(now: context.date)))
                        .font(.system(size: Tokens.FontSize.footnote, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            Spacer()
            RoundButton(label: "Terminar entrenamiento") { confirmFinish = true }
        }
        .padding(.top, 8)
    }

    private var progress: some View {
        VStack(spacing: 8) {
            HStack {
                CaptionLabel(text: "Series")
                Spacer()
                Text("\(live.doneSets)/\(live.totalSets)")
                    .font(.system(size: Tokens.FontSize.footnote, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
                    .contentTransition(.numericText())
            }
            ProgressBar(value: Double(live.doneSets) / Double(max(live.totalSets, 1)), tint: GymStyle.done)
        }
        .padding(.horizontal, 6)
        .animation(.easeInOut(duration: 0.25), value: live.doneSets)
    }

    private func exerciseCard(_ exercise: LiveExercise) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ExerciseImageView(urls: exercise.exercise.imageUrls, muscles: exercise.exercise.primaryMuscles, category: exercise.exercise.category, thumb: true)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.exercise.name)
                        .font(.system(size: 16, weight: .semibold))
                        .strikethrough(exercise.skipped)
                        .foregroundStyle(exercise.skipped ? Palette.textTertiary : Palette.textPrimary)
                    Text(exercise.previous.map { "Anterior · \($0)" } ?? "Sin marca previa")
                        .font(.caption)
                        .foregroundStyle(Palette.textTertiary)
                }
                Spacer()
                Menu {
                    Button(exercise.skipped ? "Recuperar ejercicio" : "Saltar ejercicio") {
                        withAnimation(.easeInOut(duration: 0.2)) { live.setSkipped(exerciseId: exercise.id, !exercise.skipped) }
                    }
                    Button("Cambiar ejercicio") { picker = .swap(exercise.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: Tokens.FontSize.body, weight: .light))
                        .foregroundStyle(Palette.textTertiary)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
            }
            if !exercise.skipped {
                HStack(spacing: 0) {
                    Text("SERIE").frame(width: 40, alignment: .leading)
                    Text("KG").frame(maxWidth: .infinity)
                    Text("REPS").frame(maxWidth: .infinity)
                    Color.clear.frame(width: 44, height: 1)
                }
                .font(.system(size: 10, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Palette.textTertiary)
                ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                    setRow(exercise, set, index)
                }
                HStack {
                    Button {
                        structural { try await repository.addSet(sessionExerciseId: exercise.id) }
                    } label: {
                        Text("+ Serie").font(.system(size: Tokens.FontSize.caption, weight: .medium)).foregroundStyle(Palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if exercise.sets.count > 1, let last = exercise.sets.last {
                        Button {
                            structural { try await repository.removeSet(setId: last.id) }
                        } label: {
                            Text("Quitar última").font(Tokens.Typography.caption).foregroundStyle(Palette.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .glassCard()
        .opacity(exercise.skipped ? 0.6 : 1)
    }

    private func setRow(_ exercise: LiveExercise, _ set: LiveSet, _ index: Int) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("\(index + 1)").font(.system(size: 14, weight: .medium)).monospacedDigit()
                if set.isRecord {
                    Image(systemName: "medal").font(.system(size: 10, weight: .light)).foregroundStyle(GymStyle.record)
                }
            }
            .frame(width: 40, alignment: .leading)
            numberField(
                text: Binding(
                    get: { GymText.kg(set.weightKg) },
                    set: {
                        live.setValue(exerciseId: exercise.id, setId: set.id, weightKg: Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0)
                        markDirty(exercise.id, set.id, immediate: false)
                    }
                ),
                keyboard: .decimalPad
            )
            numberField(
                text: Binding(
                    get: { String(set.reps) },
                    set: {
                        live.setValue(exerciseId: exercise.id, setId: set.id, reps: Int($0) ?? 0)
                        markDirty(exercise.id, set.id, immediate: false)
                    }
                ),
                keyboard: .numberPad
            )
            Button {
                Haptics.tap()
                withAnimation(.easeInOut(duration: 0.2)) {
                    if let seconds = live.toggle(exerciseId: exercise.id, setId: set.id) {
                        rest = RestTimer(total: seconds, now: Date())
                    }
                }
                markDirty(exercise.id, set.id, immediate: true)
            } label: {
                ZStack {
                    Circle().fill(set.completed ? GymStyle.done.opacity(0.9) : Palette.soft)
                    Image(systemName: "checkmark")
                        .font(.system(size: Tokens.FontSize.footnote, weight: .regular))
                        .foregroundStyle(set.completed ? Palette.bg0 : Palette.textTertiary)
                }
                .frame(width: 34, height: 34)
                .frame(width: 44, height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.completed ? "Desmarcar serie" : "Marcar serie")
        }
    }

    private func numberField(text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField("0", text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.system(size: 16, weight: .medium))
            .monospacedDigit()
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.sm, style: .continuous).fill(Palette.soft))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
    }

    private func restDock(_ timer: RestTimer) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let left = timer.left(now: context.date)
            let done = left == 0
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.system(size: Tokens.FontSize.body, weight: .light)).foregroundStyle(Palette.textSecondary)
                Text(done ? "¡Listo!" : "Descanso").font(.caption).foregroundStyle(Palette.textSecondary)
                Spacer(minLength: 0)
                Text(LiveSession.clock(left))
                    .font(.system(size: 24, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(done ? GymStyle.done : Palette.textPrimary)
                Spacer(minLength: 0)
                dockButton("+15") { rest?.add(15, now: Date()) }
                if !done {
                    dockIcon(timer.running ? "pause" : "play") {
                        if timer.running { rest?.pause(now: Date()) } else { rest?.resume(now: Date()) }
                    }
                }
                dockIcon(done ? "xmark" : "forward") { rest = nil }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: 420)
            .glassCard(radius: 26)
        }
    }

    private func dockButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: Tokens.FontSize.caption, weight: .semibold)).monospacedDigit()
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 40, height: 36)
        }
        .buttonStyle(.plain)
    }

    private func dockIcon(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
    }
}

extension LiveSummary: Identifiable {
    public var id: String { routineName + String(durationSeconds) }
}

struct LiveSummarySheet: View {
    let summary: LiveSummary
    let onDone: () -> Void

    var body: some View {
        FormSheet {
            VStack(spacing: 6) {
                Image(systemName: "checkmark.circle").font(.system(size: 30, weight: .light)).foregroundStyle(GymStyle.done)
                Text("Entrenamiento terminado").font(Typeface.serif(20, weight: .semibold))
                Text(summary.routineName).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            HStack(alignment: .top, spacing: 0) {
                stat("Tiempo", GymFormat.duration(summary.durationSeconds))
                stat("Volumen", "\(summary.volume.formatted()) kg")
                stat("Series", "\(summary.doneSets)/\(summary.totalSets)")
            }
            if !summary.records.isEmpty {
                VStack(spacing: 8) {
                    CaptionLabel(text: "Récords")
                    ForEach(summary.records, id: \.self) { line in
                        HStack(spacing: 8) {
                            Image(systemName: "medal").font(.system(size: 14, weight: .light)).foregroundStyle(GymStyle.record)
                            Text(line).font(.system(size: 14))
                        }
                    }
                }
            }
            RoundButton(label: "Listo", action: onDone)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            CaptionLabel(text: label)
            Text(value).font(.system(size: 17, weight: .semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

struct GymExercisePicker: View {
    let repository: GymRepository
    let onPick: (GymExercise) -> Void

    @State private var items: [CatalogExercise] = []
    @State private var query = ""

    var body: some View {
        FormSheet {
            UnderlineField(placeholder: "Buscar ejercicio", text: $query)
            VStack(spacing: 0) {
                let list = CatalogFilter.apply(items, query: query, category: nil)
                ForEach(Array(list.prefix(40).enumerated()), id: \.element.id) { index, item in
                    Button {
                        onPick(GymExercise(id: item.id, name: item.name, category: item.category, equipment: item.equipment))
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name).font(.system(size: Tokens.FontSize.body, weight: .medium))
                                Text("\(CatalogFilter.label(item.category)) · \(item.equipment)")
                                    .font(.caption)
                                    .foregroundStyle(Palette.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < min(list.count, 40) - 1 { Hairline() }
                }
            }
        }
        .task { items = (try? await repository.catalog()) ?? [] }
    }
}
#endif
