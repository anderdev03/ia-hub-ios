#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit

struct PickedID: Identifiable {
    let id: String
}

@MainActor
final class GymHomeModel: ObservableObject {
    @Published private(set) var home: GymHome?
    @Published private(set) var today = Day.today()
    @Published var errorMessage: String?

    private let repository: GymRepository

    init(repository: GymRepository) {
        self.repository = repository
    }

    func load() async {
        let day = Day.today()
        do {
            let value = try await repository.home(today: day)
            withAnimation(.easeInOut(duration: 0.25)) {
                home = value
                today = day
                errorMessage = nil
            }
        } catch {
            errorMessage = "No se pudieron cargar los datos."
        }
    }

    func calendarSessions(on day: String) -> [CalendarSession] {
        (home?.calendar ?? []).filter { $0.day.hasPrefix(day) }
    }

    func sessions(on day: String) async -> [CalendarSession] {
        let local = calendarSessions(on: day)
        if !local.isEmpty { return local }
        guard let all = try? await repository.sessions(today: today) else { return [] }
        return all.filter { $0.day.hasPrefix(day) }.map { CalendarSession(id: $0.id, day: $0.day, routineName: $0.routineName) }
    }

    func setCheck(_ item: GymRecurringItem, status: RecurringStatus?) async -> Bool {
        do {
            try await repository.setCheck(routineId: item.routineId, weekday: item.weekday, status: status)
            await load()
            return true
        } catch {
            errorMessage = "No se pudo guardar."
            return false
        }
    }
}

struct GymHomeView: View {
    @StateObject private var model: GymHomeModel
    @Environment(\.gymUserName) private var userName
    @State private var checking: GymRecurringItem?
    @State private var dayPick: PickedID?
    @State private var daySessions: [CalendarSession] = []
    @State private var sessionPick: PickedID?
    @Environment(\.financeWide) private var wide
    let repository: GymRepository
    let onClose: () -> Void

    init(repository: GymRepository, onClose: @escaping () -> Void, onOpenWeb: @escaping () -> Void) {
        _model = StateObject(wrappedValue: GymHomeModel(repository: repository))
        self.repository = repository
        self.onClose = onClose
    }

    private var dateLabel: String {
        let day = model.today
        let names = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
        let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        return "\(names[day.weekdayMondayFirst]), \(day.day) de \(months[day.month - 1])"
    }

    private func openCalendarDay(_ key: String) {
        daySessions = model.calendarSessions(on: key)
        dayPick = PickedID(id: key)
    }

    private func openHeatmapDay(_ key: String) {
        Task {
            let found = await model.sessions(on: key)
            guard !found.isEmpty else { return }
            daySessions = found
            dayPick = PickedID(id: key)
        }
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    GymHeader(title: GymGreeting.title(name: userName), subtitle: wide ? dateLabel : nil, onClose: onClose) {
                        GymReportButton(repository: repository)
                    }
                    if let home = model.home {
                        WeekCalendarCard(sessions: home.calendar, today: model.today) { openCalendarDay($0) }.staggerIn(0)
                        VStack(alignment: .leading, spacing: 26) {
                            GymRecurringCard(home: home, todayIndex: model.today.weekdayMondayFirst) { checking = $0 }
                                .staggerIn(1)
                            VolumeSection(weeks: home.weeklyVolume).staggerIn(2)
                        }
                        .frame(maxWidth: 720)
                        .frame(maxWidth: .infinity)
                        ActivityHeatmap(repository: repository, home: home, today: model.today) { openHeatmapDay($0) }
                            .padding(.horizontal, 12)
                            .frame(maxWidth: 1280)
                            .frame(maxWidth: .infinity)
                            .staggerIn(3)
                        HighlightsSection(records: home.records, today: model.today.key)
                            .staggerIn(4)
                            .frame(maxWidth: 720)
                            .frame(maxWidth: .infinity)
                    } else if let message = model.errorMessage {
                        Text(message).font(.subheadline).padding(20).glassCard()
                    } else {
                        SkeletonCard(height: 300)
                        SkeletonCard(height: 220)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .pageColumn(mobile: FinanceLayout.mobileColumn, web: FinanceLayout.webColumn)
            }
            .refreshable { await model.load() }
        }
        .task { await model.load() }
        .onAppear { Task { await model.load() } }
        .sheet(item: $dayPick) { pick in
            DaySessionsSheet(
                repository: repository,
                day: pick.id,
                sessions: daySessions,
                today: model.today
            ) { id in
                dayPick = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { sessionPick = PickedID(id: id) }
            }
        }
        .sheet(item: $sessionPick) { pick in
            SessionDetailSheet(repository: repository, id: pick.id, today: model.today)
        }
        .sheet(item: $checking) { item in
            CheckSheet(item: item, today: model.today.key) { status in
                let ok = await model.setCheck(item, status: status)
                if ok { checking = nil }
            }
        }
    }
}

struct GymRecurringCard: View {
    let home: GymHome
    let todayIndex: Int
    let onPick: (GymRecurringItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CaptionLabel(text: "Esta semana")
                Spacer()
                Text("\(home.recurringDone)/\(home.recurringTotal)")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
            }
            ProgressBar(value: Double(home.recurringDone) / Double(max(home.recurringTotal, 1)), tint: GymStyle.done)
            VStack(spacing: 0) {
                let items = home.recurring.sorted { $0.weekday < $1.weekday }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item)
                    if index < items.count - 1 { Hairline() }
                }
            }
        }
        .padding(18)
        .glassCard()
    }

    private func row(_ item: GymRecurringItem) -> some View {
        let due = DueLabel.of(weekday: item.weekday, todayIndex: todayIndex, names: GymText.weekdayNames)
        return Button {
            Haptics.tap()
            onPick(item)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon(item.status))
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(color(item.status))
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .strikethrough(item.status == .skipped)
                        .foregroundStyle(item.status == .pending ? Palette.textPrimary : Palette.textSecondary)
                    Text(subtitle(item)).font(.caption).foregroundStyle(Palette.textTertiary)
                }
                Spacer(minLength: 8)
                if item.status == .pending {
                    pill(due)
                }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pill(_ due: DueLabel) -> some View {
        let tint: Color = due.tone == .overdue ? GymStyle.overdue : (due.tone == .today ? GymStyle.accent : Palette.textSecondary)
        let fill: Color = due.tone == .overdue ? GymStyle.overdue.opacity(0.14) : (due.tone == .today ? GymStyle.fill.opacity(0.22) : Palette.soft)
        return Text(due.text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(fill))
    }

    private func subtitle(_ item: GymRecurringItem) -> String {
        var parts = [GymText.weekdayNames[item.weekday], item.exerciseCount == 1 ? "1 ejercicio" : "\(item.exerciseCount) ejercicios"]
        if let avg = item.avgMinutes { parts.append("~\(avg) min") }
        return parts.joined(separator: " · ")
    }

    private func icon(_ status: RecurringStatus) -> String {
        switch status {
        case .done: return "checkmark.circle"
        case .skipped: return "forward.circle"
        case .pending: return "circle"
        }
    }

    private func color(_ status: RecurringStatus) -> Color {
        switch status {
        case .done: return GymStyle.done
        case .skipped: return GymStyle.skipped
        case .pending: return Palette.textTertiary
        }
    }
}

struct CheckSheet: View {
    let item: GymRecurringItem
    let today: String
    let onApply: (RecurringStatus?) async -> Void

    @State private var busy = false

    private var bySession: Bool { item.status == .done && item.doneDay != nil }

    var body: some View {
        FormSheet {
            VStack(spacing: 4) {
                Text(item.name).font(Typeface.serif(20, weight: .semibold))
                Text("\(GymText.weekdayNames[item.weekday]) · \(item.exerciseCount) ejercicios")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            HStack {
                Text("Última vez").foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(GymText.lastLabel(item.lastDay, today: today)).fontWeight(.medium)
            }
            .font(.system(size: 14))
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.soft))

            if bySession, let day = item.doneDay {
                Text("Hecho · \(DayLabel.text(Day(key: day) ?? Day.today()))")
                    .font(.subheadline)
                    .foregroundStyle(GymStyle.done)
            } else {
                VStack(spacing: 8) {
                    if item.status != .done {
                        action("checkmark", "Marcar como realizado", nil, primary: true) { await onApply(.done) }
                    }
                    if item.status != .skipped {
                        action("forward", "Posponer esta semana", "No cuenta como fallo") { await onApply(.skipped) }
                    }
                    if item.status != .pending {
                        action("arrow.uturn.backward", "Volver a pendiente", nil) { await onApply(nil) }
                    }
                }
            }
        }
    }

    private func action(_ symbol: String, _ title: String, _ detail: String?, primary: Bool = false, run: @escaping () async -> Void) -> some View {
        Button {
            guard !busy else { return }
            busy = true
            Haptics.tap()
            Task {
                await run()
                busy = false
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 15, weight: .light)).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    if let detail {
                        Text(detail).font(.system(size: 11)).foregroundStyle(Palette.textSecondary)
                    }
                }
                Spacer()
            }
            .foregroundStyle(primary ? GymStyle.onFill : Palette.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(primary ? GymStyle.fill : Palette.soft))
            .opacity(busy ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

struct VolumeSection: View {
    let weeks: [WeekVolume]
    @State private var selected: Int?

    private var index: Int { selected ?? max(weeks.count - 1, 0) }

    var body: some View {
        let maxVolume = max(weeks.map(\.volume).max() ?? 1, 1)
        let current = weeks.indices.contains(index) ? weeks[index] : nil
        let previous = index > 0 && weeks.indices.contains(index - 1) ? weeks[index - 1] : nil
        let delta: Int? = {
            guard let current, let previous, previous.volume > 0 else { return nil }
            return Int(((current.volume - previous.volume) / previous.volume * 100).rounded())
        }()
        return VStack(spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    CaptionLabel(text: "Volumen")
                    Text(rangeLabel(current)).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Int(current?.volume ?? 0).formatted())
                        .font(.system(size: 20, weight: .bold))
                        .monospacedDigit()
                    Text("kg").font(.caption).foregroundStyle(Palette.textSecondary)
                    if let delta {
                        Text("\(delta >= 0 ? "+" : "")\(delta)%")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(delta >= 0 ? GymStyle.done : Palette.textTertiary)
                            .padding(.leading, 4)
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(weeks.enumerated()), id: \.element.id) { i, week in
                    let on = i == index
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.25)) { selected = selected == i ? nil : i }
                    } label: {
                        VStack(spacing: 6) {
                            ZStack(alignment: .bottom) {
                                Color.clear.frame(height: 80)
                                Capsule()
                                    .fill(on ? GymStyle.fill : Palette.textTertiary.opacity(0.28))
                                    .frame(width: 24, height: max(4, 80 * week.volume / maxVolume))
                            }
                            Text(label(i))
                                .font(.system(size: 10))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize()
                                .foregroundStyle(on ? Palette.textPrimary : Palette.textTertiary)
                        }
                        .frame(maxWidth: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(shortDate(week.start)): \(Int(week.volume)) kg")
                }
            }
            .frame(maxWidth: .infinity)
            .revealOnAppear(.vertical)
        }
        .padding(.horizontal, 12)
    }

    private func shortDate(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return "\(day.day) \(Day.shortMonthNames[day.month - 1])"
    }

    private func label(_ i: Int) -> String {
        guard let day = Day(key: weeks[i].start) else { return "" }
        let changed = i == 0 || Day(key: weeks[i - 1].start)?.month != day.month
        return changed ? shortDate(weeks[i].start) : String(day.day)
    }

    private func rangeLabel(_ week: WeekVolume?) -> String {
        guard let week else { return "" }
        if week.id == weeks.last?.id { return "Esta semana" }
        guard let start = Day(key: week.start) else { return "" }
        return "\(shortDate(week.start)) – \(shortDate(start.adding(days: 6).key))"
    }
}

struct HighlightsSection: View {
    let records: [RecordItem]
    let today: String

    var body: some View {
        VStack(spacing: 24) {
            if !records.isEmpty {
                VStack(spacing: 8) {
                    CaptionLabel(text: "Récords recientes")
                    VStack(spacing: 2) {
                        ForEach(records) { record in
                            HStack(spacing: 12) {
                                Image(systemName: "medal")
                                    .font(.system(size: 15, weight: .light))
                                    .foregroundStyle(GymStyle.record)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(record.exercise).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Text(GymText.ago(record.day, today: today)).font(.caption).foregroundStyle(Palette.textTertiary)
                                }
                                Spacer()
                                Text("\(GymText.kg(record.weightKg)) kg × \(record.reps)")
                                    .font(.system(size: 13))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.textSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
    }
}
#endif
