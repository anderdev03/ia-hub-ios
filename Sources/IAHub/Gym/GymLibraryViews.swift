#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit
import HubCore

@MainActor
final class GymStore: ObservableObject {
    @Published var range: GymRange = .all
    @Published private(set) var sessions: [GymSession]?
    @Published private(set) var progress: ProgressData?
    @Published private(set) var catalog: [CatalogExercise]?
    @Published private(set) var strength: StrengthData?
    @Published private(set) var strengthFailed = false
    @Published private(set) var strengthLoading = false
    @Published private(set) var muscleVolume: MuscleVolumeData?
    @Published private(set) var muscleVolumeFailed = false
    @Published var strengthExerciseId: String?
    @Published private(set) var today = Day.today()

    private var progressLoaded: GymRange?
    private var muscleLoaded: GymRange?
    private var strengthLoaded: StrengthLoadKey?

    private struct StrengthLoadKey: Equatable {
        let range: GymRange
        let exerciseId: String?
    }

    let repository: GymRepository

    init(repository: GymRepository) {
        self.repository = repository
    }

    var visibleSessions: [GymSession] {
        GymSession.inRange(sessions ?? [], range: range, today: today)
    }

    func loadSessions() async {
        let day = Day.today()
        if let value = try? await repository.sessions(today: day) {
            withAnimation(.easeInOut(duration: 0.25)) {
                sessions = value
                today = day
            }
        }
    }

    func loadProgress(force: Bool = false) async {
        let current = range
        if !force, progress != nil, progressLoaded == current { return }
        if let value = try? await repository.progress(range: current, today: today) {
            guard current == range else { return }
            progressLoaded = current
            withAnimation(.easeInOut(duration: 0.25)) { progress = value }
        }
    }

    func loadMuscleVolume(force: Bool = false) async {
        let current = range
        if !force, muscleVolume != nil, muscleLoaded == current { return }
        do {
            let value = try await repository.muscleVolume(range: current, today: today)
            guard current == range else { return }
            muscleLoaded = current
            muscleVolumeFailed = false
            withAnimation(.easeInOut(duration: 0.25)) { muscleVolume = value }
        } catch {
            if muscleVolume == nil { muscleVolumeFailed = true }
        }
    }

    func loadStrength(force: Bool = false) async {
        let key = StrengthLoadKey(range: range, exerciseId: strengthExerciseId)
        if !force, strength != nil, strengthLoaded == key { return }
        strengthLoading = true
        defer { strengthLoading = false }
        do {
            let value = try await repository.strength(exerciseId: key.exerciseId, range: key.range, today: today)
            guard key == StrengthLoadKey(range: range, exerciseId: strengthExerciseId) else { return }
            strengthLoaded = key
            strengthFailed = false
            withAnimation(.easeInOut(duration: 0.25)) { strength = value }
        } catch {
            if strength == nil { strengthFailed = true }
        }
    }

    func loadCatalog() async {
        if let value = try? await repository.catalog() {
            withAnimation(.easeInOut(duration: 0.25)) { catalog = value }
        }
    }
}

private func longDate(_ key: String) -> String {
    guard let day = Day(key: key) else { return key }
    let names = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]
    return "\(names[day.weekdayMondayFirst]) \(day.day) \(Day.shortMonthNames[day.month - 1])"
}

struct GymHistoryView: View {
    @ObservedObject var store: GymStore
    let onClose: () -> Void
    @State private var open: PickedID?

    var body: some View {
        GymPage(title: "Histórico", onClose: onClose, refresh: { await store.loadSessions() }, range: $store.range) {
            if let all = store.sessions {
                let list = store.visibleSessions
                if list.isEmpty {
                    EmptyNote(text: all.isEmpty ? "Aún no tienes entrenamientos guardados." : "No hay entrenamientos en este rango.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, session in
                            row(session)
                            if index < list.count - 1 { Hairline() }
                        }
                    }
                    .padding(.horizontal, 18)
                    .glassCard()
                }
            } else {
                SkeletonCard(height: 320)
            }
        }
        .task { if store.sessions == nil { await store.loadSessions() } }
        .sheet(item: $open) { pick in
            SessionDetailSheet(repository: store.repository, id: pick.id, today: store.today)
        }
    }

    private func row(_ session: GymSession) -> some View {
        Button {
            Haptics.tap()
            open = PickedID(id: session.id)
        } label: {
            rowContent(session)
        }
        .buttonStyle(.plain)
    }

    private func rowContent(_ session: GymSession) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(session.routineName ?? "Entrenamiento").font(.system(size: 16, weight: .medium)).lineLimit(1)
                Text("\(longDate(session.day)) · \(session.exerciseCount) ejercicio\(session.exerciseCount == 1 ? "" : "s") · \(session.doneSets)/\(session.totalSets) series")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text("\(Int(session.volume.rounded()).formatted()) kg").font(.system(size: 15, weight: .medium)).monospacedDigit()
                Text(session.durationSeconds.map(GymFormat.duration) ?? "—")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
            }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .light)).foregroundStyle(Palette.textTertiary)
        }
        .padding(.vertical, 18)
        .contentShape(Rectangle())
    }
}

struct GymProgressView: View {
    @ObservedObject var store: GymStore
    let onClose: () -> Void
    @State private var tab: ProgressTab = .routines
    @State private var target: ProgressTarget?

    private struct LoadKey: Equatable {
        let range: GymRange
        let tab: ProgressTab
        let exerciseId: String?
    }

    var body: some View {
        GymPage(title: "Progreso", onClose: onClose, refresh: refresh, range: $store.range) {
            GymTabRow(items: ProgressTab.allCases, title: { $0.label }, selection: $tab)
            summary
        } content: {
            switch tab {
            case .strength:
                GymStrengthSection(store: store)
            case .muscles:
                GymMuscleSection(store: store)
                rowsList(.muscles)
            case .routines:
                rowsList(.routines)
            case .exercises:
                rowsList(.exercises)
            }
        }
        .task(id: LoadKey(range: store.range, tab: tab, exerciseId: store.strengthExerciseId)) {
            if store.sessions == nil { await store.loadSessions() }
            switch tab {
            case .strength:
                await store.loadStrength()
            case .muscles:
                await store.loadMuscleVolume()
                await store.loadProgress()
            case .routines, .exercises:
                await store.loadProgress()
            }
        }
        .sheet(item: $target) { item in
            ProgressDetailSheet(repository: store.repository, target: item, range: store.range, today: store.today)
        }
    }

    private func refresh() async {
        await store.loadSessions()
        switch tab {
        case .strength: await store.loadStrength(force: true)
        case .muscles:
            await store.loadMuscleVolume(force: true)
            await store.loadProgress(force: true)
        case .routines, .exercises: await store.loadProgress(force: true)
        }
    }

    private var summary: some View {
        let loaded = store.sessions != nil
        return GymStatLine(items: StatLineText.summary(SessionStats(store.visibleSessions)), trailing: store.range.unit)
            .redacted(reason: loaded ? [] : .placeholder)
            .animation(.easeInOut(duration: 0.25), value: store.range)
    }

    @ViewBuilder
    private func rowsList(_ section: ProgressSection) -> some View {
        if let progress = store.progress {
            let rows = progress.rows(section)
            if rows.isEmpty {
                if section != .muscles || store.muscleVolume?.muscles.isEmpty != false {
                    EmptyNote(text: store.range == .all ? "Todavía no hay datos. Completa series en un entrenamiento y aparecerán aquí." : "No hay datos en este rango.")
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        Button {
                            Haptics.tap()
                            target = ProgressTarget(section: section, row: row)
                        } label: {
                            progressRow(row)
                        }
                        .buttonStyle(.plain)
                        if index < rows.count - 1 { Hairline() }
                    }
                }
                .padding(.horizontal, 18)
                .glassCard()
                .id(section)
                .transition(.opacity)
            }
        } else {
            SkeletonCard(height: 280)
        }
    }

    private func progressRow(_ row: ProgressRow) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(row.title).font(.system(size: 16, weight: .medium)).lineLimit(1)
                Text(row.subtitle).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(row.value).font(.system(size: 15, weight: .medium)).monospacedDigit()
                Text(row.hint).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            trend(row.trend)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .light)).foregroundStyle(Palette.textTertiary)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func trend(_ value: TrendDirection?) -> some View {
        switch value {
        case .up:
            Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .regular)).foregroundStyle(Palette.sage).frame(width: 20)
        case .down:
            Image(systemName: "arrow.down.right").font(.system(size: 14, weight: .regular)).foregroundStyle(Palette.rose).frame(width: 20)
        case .flat:
            Image(systemName: "minus").font(.system(size: 14, weight: .regular)).foregroundStyle(Palette.textTertiary).frame(width: 20)
        case nil:
            Color.clear.frame(width: 20, height: 1)
        }
    }
}

struct GymExercisesView: View {
    @ObservedObject var store: GymStore
    let onClose: () -> Void

    @State private var query = ""
    @State private var category: String?
    @State private var expanded: Set<String> = []
    @State private var detail: CatalogExercise?
    @Environment(\.financeWide) private var wide

    private let collapsedLimit = 12

    var body: some View {
        GymPage(title: "Ejercicios", onClose: onClose, refresh: { await store.loadCatalog() }) {
            if let items = store.catalog {
                let filtered = CatalogFilter.apply(items, query: query, category: category)
                let filtersActive = !query.trimmingCharacters(in: .whitespaces).isEmpty || category != nil
                filterCard(count: filtered.count, active: filtersActive)
                if filtered.isEmpty {
                    EmptyNote(text: "Ningún ejercicio coincide con esos filtros.")
                }
                ForEach(CatalogFilter.groups(filtered)) { group in
                    groupCard(group.category, group.items, showAll: filtersActive)
                }
            } else {
                SkeletonCard(height: 160)
                SkeletonCard(height: 260)
            }
        }
        .task { if store.catalog == nil { await store.loadCatalog() } }
        .sheet(item: $detail) { item in ExerciseDetailSheet(item: item) }
    }

    private func filterCard(count: Int, active: Bool) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .light)).foregroundStyle(Palette.textTertiary)
                TextField(
                    "Buscar por nombre, músculo o material…",
                    text: $query,
                    prompt: Text("Buscar por nombre, músculo o material…").foregroundColor(Palette.textTertiary.opacity(0.7))
                )
                .font(.system(size: 15))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .light)).foregroundStyle(Palette.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) { Hairline() }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { category = nil }
                    } label: { DotTab(title: "Todas", selected: category == nil, flexible: false) }
                        .buttonStyle(.plain)
                    ForEach(CatalogFilter.categories, id: \.self) { item in
                        Button {
                            Haptics.selection()
                            withAnimation(.easeInOut(duration: 0.18)) { category = item }
                        } label: { DotTab(title: CatalogFilter.label(item), selected: category == item, flexible: false) }
                            .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Text("\(count) ejercicio\(count == 1 ? "" : "s")").font(.caption).foregroundStyle(Palette.textTertiary)
                Spacer()
                if active {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            query = ""
                            category = nil
                        }
                    } label: {
                        Label { Text("Limpiar filtros") } icon: { Image(systemName: "xmark").font(.system(size: 10, weight: .light)) }
                            .font(.caption)
                            .foregroundStyle(Palette.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(18)
        .glassCard()
    }

    private func groupCard(_ category: String, _ items: [CatalogExercise], showAll: Bool) -> some View {
        let isExpanded = expanded.contains(category) || showAll
        let shown = isExpanded ? items : Array(items.prefix(collapsedLimit))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: wide ? 4 : 2)
        return VStack(alignment: .leading, spacing: 14) {
            CaptionLabel(text: "\(CatalogFilter.label(category)) · \(items.count)")
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(shown) { item in
                    Button {
                        Haptics.tap()
                        detail = item
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            ExerciseImageView(
                                urls: item.imageUrls,
                                muscles: item.primaryMuscles.isEmpty ? [item.primaryMuscle] : item.primaryMuscles,
                                category: item.category,
                                thumb: true
                            )
                            .aspectRatio(3 / 2, contentMode: .fit)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.system(size: 14, weight: .medium))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text([item.equipment, item.primaryMuscle].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Palette.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 4)
                            .padding(.bottom, 4)
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.soft))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if !showAll && items.count > collapsedLimit {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        if expanded.contains(category) { expanded.remove(category) } else { expanded.insert(category) }
                    }
                } label: {
                    Text(isExpanded ? "Ver menos" : "Ver todos (\(items.count))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .glassCard()
    }
}

struct ExerciseDetailSheet: View {
    let item: CatalogExercise

    var body: some View {
        FormSheet {
            ExerciseImageView(
                urls: item.imageUrls,
                muscles: item.primaryMuscles.isEmpty ? [item.primaryMuscle] : item.primaryMuscles,
                category: item.category
            )
            .frame(height: 220)
            VStack(spacing: 6) {
                Text(item.name).font(Typeface.serif(22, weight: .semibold)).multilineTextAlignment(.center)
                Text(CatalogFilter.label(item.category)).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            VStack(spacing: 0) {
                detailRow("Músculo principal", item.primaryMuscle)
                Hairline()
                detailRow("Material", item.equipment)
                Hairline()
                detailRow("Nivel", item.level)
                Hairline()
                detailRow("Tipo", item.kind)
            }
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Palette.textSecondary)
            Spacer()
            Text(value).fontWeight(.medium)
        }
        .font(.system(size: 14))
        .padding(.vertical, 13)
    }
}

struct GymSettingsView: View {
    let webURL: URL
    let onOpenWeb: () -> Void
    let onLogout: () -> Void
    @AppStorage("finance.appearance") private var appearance = "dark"
    @AppStorage("gym.apiBase") private var apiBase = ""
    @AppStorage("gym.bypass") private var bypass = ""
    @Environment(\.dismiss) private var dismiss

    private let equipment = [
        "2 mancuernas ajustables de 2,5 a 7,5 kg cada una",
        "Barra larga con discos: 2×5 kg, 2×10 kg y 2×20 kg",
        "Rack con polea alta y baja (Power Rack 900)",
        "Agarres de polea: barra recta, barra angular, cuerda y TRX",
        "Banco reclinable de -30° a ~90°",
        "Goma elástica",
    ]

    var body: some View {
        FormSheet {
            VStack(spacing: 10) {
                CaptionLabel(text: "Apariencia")
                SoftSegmented(
                    options: [(key: "dark", label: "Oscuro"), (key: "light", label: "Claro")],
                    selection: $appearance
                )
                .frame(maxWidth: 260)
            }
            VStack(alignment: .leading, spacing: 10) {
                CaptionLabel(text: "Equipamiento").frame(maxWidth: .infinity)
                ForEach(equipment, id: \.self) { line in
                    HStack(alignment: .top, spacing: 10) {
                        Circle().fill(Palette.textTertiary).frame(width: 3, height: 3).padding(.top, 7)
                        Text(line).font(.system(size: 13)).foregroundStyle(Palette.textSecondary)
                    }
                }
            }
            VStack(spacing: 8) {
                CaptionLabel(text: "Servidor (pruebas)")
                UnderlineField(placeholder: "https://…/api/mobile", text: $apiBase, keyboard: .URL)
                UnderlineField(placeholder: "Secreto de bypass de Vercel (si el preview está protegido)", text: $bypass)
                Text("Vacío usa el de producción. Se aplica al reabrir Gym.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textTertiary)
            }
            HStack(spacing: 22) {
                Button {
                    dismiss()
                    onOpenWeb()
                } label: {
                    Text("Abrir versión web")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                Button {
                    dismiss()
                    onLogout()
                } label: {
                    Text("Cerrar sesión")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.rose)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
#endif
