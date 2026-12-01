#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit
import HubDesign

@MainActor
final class GymActivityModel: ObservableObject {
    @Published var year: Int
    @Published private(set) var past: [Int: [GymActivityDay]] = [:]
    @Published private(set) var loadingYear: Int?
    @Published private(set) var failedYear: Int?

    private let repository: GymRepository
    private let currentYear: Int

    init(repository: GymRepository, currentYear: Int) {
        self.repository = repository
        self.currentYear = currentYear
        year = currentYear
    }

    func select(_ value: Int) async {
        year = value
        guard value != currentYear, past[value] == nil else { return }
        loadingYear = value
        failedYear = nil
        do {
            let result = try await repository.activity(year: value)
            past[value] = result.activity
        } catch {
            failedYear = value
        }
        loadingYear = nil
    }
}

private struct ActivityWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct ActivityHeatmap: View {
    let home: GymHome
    let today: Day
    let onOpenDay: (String) -> Void

    @StateObject private var model: GymActivityModel
    @State private var selected: Day?
    @State private var width: CGFloat = 0

    private let rowLabelWidth: CGFloat = 12
    private let labelsHeight: CGFloat = 14
    private let columnSpacing: CGFloat = 6
    private let compactCell: CGFloat = 16
    private let wideBreakpoint = Tokens.Breakpoint.lg

    init(repository: GymRepository, home: GymHome, today: Day, onOpenDay: @escaping (String) -> Void) {
        _model = StateObject(wrappedValue: GymActivityModel(repository: repository, currentYear: today.year))
        self.home = home
        self.today = today
        self.onOpenDay = onOpenDay
    }

    private var years: [Int] {
        ActivityGrid.years(today: today, activityYears: home.activityYears)
    }

    private var grid: ActivityGrid {
        let items = model.year == today.year ? home.activity : (model.past[model.year] ?? [])
        return ActivityGrid.build(year: model.year, today: today, activity: items)
    }

    private var gap: CGFloat { 3 }
    private var isWide: Bool { width >= wideBreakpoint }

    private func cellSize(_ weeks: Int) -> CGFloat {
        guard isWide else { return compactCell }
        let available = width - rowLabelWidth - columnSpacing - gap * CGFloat(weeks - 1)
        return max(0, available / CGFloat(weeks))
    }

    private func level(_ value: Int) -> Color {
        if value <= 0 { return Palette.textTertiary.opacity(0.18) }
        let table = ActivityGrid.levelOpacity
        return Palette.accent.opacity(table[min(value, table.count - 1)])
    }

    var body: some View {
        let grid = grid
        let cells = grid.weeks.flatMap { $0 }.compactMap { $0 }
        let info: ActivityCell? = {
            if let selected { return cells.first { $0.day == selected } }
            return grid.isCurrent ? cells.first { $0.isToday } : nil
        }()
        return VStack(alignment: .leading, spacing: 10) {
            header(grid)
            yearPills
            heat(grid)
            HStack(alignment: .center, spacing: 12) {
                Text(infoText(info))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                legend
            }
            .frame(minHeight: 18)
        }
    }

    private func infoText(_ cell: ActivityCell?) -> String {
        if let cell { return ActivityGrid.detail(cell) }
        if model.loadingYear == model.year { return "Cargando…" }
        if model.failedYear == model.year { return "No se pudo cargar el año." }
        return "Toca un día para ver su entrenamiento"
    }

    private func header(_ grid: ActivityGrid) -> some View {
        let streak = HStack(spacing: 4) {
            Image(systemName: "flame").hubFont(\.caption, weight: .regular)
            Text(ActivityGrid.streakLabel(home.streak)).font(.caption).monospacedDigit()
        }
        .foregroundStyle(home.streak > 0 ? GymStyle.streak : Palette.textTertiary)
        let summary = Text(grid.summary).font(.caption).monospacedDigit().foregroundStyle(Palette.textSecondary)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                CaptionLabel(text: "Actividad")
                streak
                Spacer(minLength: 8)
                summary
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    CaptionLabel(text: "Actividad")
                    streak
                }
                summary
            }
        }
    }

    private var yearPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(years, id: \.self) { value in
                    let on = value == model.year
                    Button {
                        Haptics.selection()
                        selected = nil
                        Task { await model.select(value) }
                    } label: {
                        Text(String(value))
                            .hubFont(\.caption, weight: .medium, digits: true)
                            .foregroundStyle(on ? Palette.textPrimary : Palette.textTertiary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(on ? Palette.soft : Color.clear))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func heat(_ grid: ActivityGrid) -> some View {
        let weeks = grid.weekCount
        let cell = cellSize(weeks)
        let step = cell + gap
        let height = labelsHeight + 7 * cell + 6 * gap
        let gridWidth = CGFloat(weeks) * cell + CGFloat(weeks - 1) * gap
        let anchorEnd = grid.isCurrent
        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: width > 0 ? height : 0)
            .background(GeometryReader { proxy in
                Color.clear.preference(key: ActivityWidthKey.self, value: proxy.size.width)
            })
            .onPreferenceChange(ActivityWidthKey.self) { width = $0 }
            .overlay(alignment: .topLeading) {
                if width > 0 {
                    HStack(alignment: .top, spacing: columnSpacing) {
                        Canvas { context, _ in
                            drawRowLabels(&context, cell: cell, step: step)
                        }
                        .frame(width: rowLabelWidth, height: height)
                        .accessibilityHidden(true)
                        if isWide {
                            gridCanvas(grid, cell: cell, step: step, width: gridWidth, height: height)
                        } else {
                            ScrollViewReader { proxy in
                                ScrollView(.horizontal, showsIndicators: false) {
                                    gridCanvas(grid, cell: cell, step: step, width: gridWidth, height: height)
                                        .overlay(alignment: .topLeading) { Color.clear.frame(width: 1, height: 1).id("heat-start") }
                                        .overlay(alignment: .topTrailing) { Color.clear.frame(width: 1, height: 1).id("heat-end") }
                                }
                                .onAppear { scroll(proxy, end: anchorEnd) }
                                .onChange(of: model.year) { _ in scroll(proxy, end: anchorEnd) }
                                .onChange(of: width) { _ in scroll(proxy, end: anchorEnd) }
                            }
                            .frame(height: height)
                        }
                    }
                    .frame(width: width, alignment: .leading)
                }
            }
    }

    private func scroll(_ proxy: ScrollViewProxy, end: Bool) {
        DispatchQueue.main.async {
            proxy.scrollTo(end ? "heat-end" : "heat-start", anchor: end ? .trailing : .leading)
        }
    }

    private func gridCanvas(_ grid: ActivityGrid, cell: CGFloat, step: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        Canvas { context, size in
            draw(&context, size: size, grid: grid, cell: cell, step: step)
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            SpatialTapGesture().onEnded { value in
                tap(value.location, grid: grid, step: step)
            }
        )
        .accessibilityElement()
        .accessibilityLabel(grid.isCurrent ? "Mapa de actividad del último año" : "Mapa de actividad de \(grid.year)")
        .accessibilityValue(grid.summary)
    }

    private func drawRowLabels(_ context: inout GraphicsContext, cell: CGFloat, step: CGFloat) {
        for (index, label) in ActivityGrid.rowLabels.enumerated() where !label.isEmpty {
            let text = context.resolve(Text(label).font(Tokens.Typography.font(\Tokens.FontSize.micro)).foregroundColor(Palette.textTertiary))
            context.draw(text, at: CGPoint(x: 0, y: labelsHeight + CGFloat(index) * step + cell / 2), anchor: .leading)
        }
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, grid: ActivityGrid, cell: CGFloat, step: CGFloat) {
        let labelColor = Palette.textTertiary
        for (index, label) in grid.monthLabels.enumerated() where !label.isEmpty {
            let text = context.resolve(Text(label).font(Tokens.Typography.font(\Tokens.FontSize.micro)).foregroundColor(labelColor))
            let textWidth = text.measure(in: size).width
            let x = min(CGFloat(index) * step, size.width - textWidth)
            context.draw(text, at: CGPoint(x: x, y: labelsHeight / 2), anchor: .leading)
        }
        let radius = min(3, cell * 0.25)
        for (w, week) in grid.weeks.enumerated() {
            for (d, item) in week.enumerated() {
                guard let item else { continue }
                let rect = CGRect(x: CGFloat(w) * step, y: labelsHeight + CGFloat(d) * step, width: cell, height: cell)
                let path = Path(roundedRect: rect, cornerRadius: radius)
                context.fill(path, with: .color(level(item.level)))
                if item.day == selected {
                    context.stroke(path, with: .color(Palette.textPrimary), lineWidth: 1.5)
                } else if item.isToday {
                    context.stroke(path, with: .color(Palette.textSecondary), lineWidth: 1.5)
                }
            }
        }
    }

    private func tap(_ point: CGPoint, grid: ActivityGrid, step: CGFloat) {
        guard let hit = ActivityGrid.cellIndex(
            x: Double(point.x),
            y: Double(point.y - labelsHeight),
            cell: Double(step),
            gap: 0,
            weeks: grid.weekCount
        ), let item = grid.weeks[hit.week][hit.weekday] else { return }
        Haptics.selection()
        selected = item.day
        if item.hasActivity { onOpenDay(item.day.key) }
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("Menos").hubFont(\.micro)
            ForEach(0..<5, id: \.self) { value in
                RoundedRectangle(cornerRadius: Tokens.Radius.xxs, style: .continuous)
                    .fill(level(value))
                    .frame(width: 10, height: 10)
            }
            Text("Más").hubFont(\.micro)
        }
        .foregroundStyle(Palette.textTertiary)
        .accessibilityHidden(true)
    }
}
#endif
