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
    @Published private(set) var today = Day.today()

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

    func loadProgress() async {
        let current = range
        if let value = try? await repository.progress(range: current, today: today) {
            guard current == range else { return }
            withAnimation(.easeInOut(duration: 0.25)) { progress = value }
        }
    }

    func loadCatalog() async {
        if let value = try? await repository.catalog() {
            withAnimation(.easeInOut(duration: 0.25)) { catalog = value }
        }
    }
}

struct GymRangeBar: View {
    @Binding var range: GymRange

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
            .padding(.horizontal, 4)
        }
    }
}

private struct GymPage<Content: View>: View {
    let title: String
    let onClose: () -> Void
    let refresh: () async -> Void
    let content: Content

    init(title: String, onClose: @escaping () -> Void, refresh: @escaping () async -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.onClose = onClose
        self.refresh = refresh
        self.content = content()
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    GymHeader(title: title, subtitle: nil, onClose: onClose)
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

private struct EmptyCard: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Palette.textSecondary)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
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
        GymPage(title: "Histórico", onClose: onClose, refresh: { await store.loadSessions() }) {
            GymRangeBar(range: $store.range)
            if let all = store.sessions {
                let list = store.visibleSessions
                if list.isEmpty {
                    EmptyCard(text: all.isEmpty ? "Aún no tienes entrenamientos guardados." : "No hay entrenamientos en este rango.")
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
    @State private var view: ProgressSection = .routines
    @State private var target: ProgressTarget?

    var body: some View {
        GymPage(title: "Progreso", onClose: onClose, refresh: {
            await store.loadSessions()
            await store.loadProgress()
        }) {
            HStack(spacing: 14) {
                ForEach(ProgressSection.allCases) { item in
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.18)) { view = item }
                    } label: {
                        DotTab(title: item.label, selected: item == view, flexible: false)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            GymRangeBar(range: $store.range)
            stats
            if let progress = store.progress {
                let rows = progress.rows(view)
                if rows.isEmpty {
                    EmptyCard(text: store.range == .all ? "Todavía no hay datos. Completa series en un entrenamiento y aparecerán aquí." : "No hay datos en este rango.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            Button {
                                Haptics.tap()
                                target = ProgressTarget(section: view, row: row)
                            } label: {
                                progressRow(row)
                            }
                            .buttonStyle(.plain)
                            if index < rows.count - 1 { Hairline() }
                        }
                    }
                    .padding(.horizontal, 18)
                    .glassCard()
                    .id(view)
                    .transition(.opacity)
                }
            } else {
                SkeletonCard(height: 280)
            }
        }
        .task(id: store.range) {
            if store.sessions == nil { await store.loadSessions() }
            await store.loadProgress()
        }
        .sheet(item: $target) { item in
            ProgressDetailSheet(repository: store.repository, target: item, range: store.range, today: store.today)
        }
    }

    private var stats: some View {
        let s = SessionStats(store.visibleSessions)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 24) {
                stat("figure.strengthtraining.traditional", "Sesiones", s.sessions.formatted(), store.range.unit)
                stat("clock", "Tiempo", s.minutes.formatted(), "minutos \(store.range.unit)")
                stat("scalemass", "Volumen", s.volume.formatted(), "kg \(store.range.unit)")
            }
            VStack(alignment: .leading, spacing: 18) {
                stat("figure.strengthtraining.traditional", "Sesiones", s.sessions.formatted(), store.range.unit)
                stat("clock", "Tiempo", s.minutes.formatted(), "minutos \(store.range.unit)")
                stat("scalemass", "Volumen", s.volume.formatted(), "kg \(store.range.unit)")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .animation(.easeInOut(duration: 0.25), value: store.range)
    }

    private func stat(_ symbol: String, _ label: String, _ value: String, _ unit: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 42, height: 42)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.soft))
            VStack(alignment: .leading, spacing: 3) {
                CaptionLabel(text: label)
                Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
                Text(unit).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .padding(.vertical, 18)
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
                    EmptyCard(text: "Ningún ejercicio coincide con esos filtros.")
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
