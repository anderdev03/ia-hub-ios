#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit
import GymKit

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
            home = try await repository.home(today: day)
            today = day
            errorMessage = nil
        } catch {
            errorMessage = "No se pudieron cargar los datos."
        }
    }
}

private let weekdayNames = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]

struct GymHomeView: View {
    @StateObject private var model: GymHomeModel
    let onClose: () -> Void
    let onOpenWeb: () -> Void

    init(repository: GymRepository, onClose: @escaping () -> Void, onOpenWeb: @escaping () -> Void) {
        _model = StateObject(wrappedValue: GymHomeModel(repository: repository))
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GymHeader(title: "Gym", subtitle: "Hey there", onClose: onClose)
                    if let home = model.home {
                        CalendarCard(sessions: home.calendar, today: model.today)
                        GymRecurringCard(home: home, todayIndex: model.today.weekdayMondayFirst)
                        VolumeCard(weeks: home.weeklyVolume)
                        HighlightsCard(streak: home.streak, records: home.records)
                    } else if let message = model.errorMessage {
                        Text(message).font(.subheadline).padding(20).glassCard()
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.load() }
        }
        .task { await model.load() }
    }
}

struct CalendarCard: View {
    let sessions: [CalendarSession]
    let today: Day
    @State private var offset = 0

    private var month: Day { today.firstOfMonth(offset: offset) }

    var body: some View {
        let weeks = MonthGrid.weeks(month: month, today: today, sessions: sessions)
        VStack(spacing: 12) {
            HStack {
                Text(MonthGrid.title(for: month)).font(.subheadline.weight(.semibold))
                Spacer()
                Button { offset -= 1 } label: { Image(systemName: "chevron.left").font(.system(size: 14, weight: .light)).frame(width: 32, height: 32) }
                    .buttonStyle(.plain)
                Button { offset += 1 } label: { Image(systemName: "chevron.right").font(.system(size: 14, weight: .light)).frame(width: 32, height: 32) }
                    .buttonStyle(.plain)
            }
            HStack(spacing: 0) {
                ForEach(Array(MonthGrid.weekdayLabels.enumerated()), id: \.offset) { _, label in
                    Text(label).font(.caption2).foregroundStyle(Palette.textSecondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(week) { cell in
                        VStack(spacing: 3) {
                            Text("\(cell.day.day)")
                                .font(.system(size: 14, weight: cell.isToday ? .bold : .regular))
                                .foregroundStyle(cell.inMonth ? Palette.textPrimary : Palette.textTertiary.opacity(0.4))
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(cell.isToday ? GymStyle.accent.opacity(0.25) : Color.clear))
                            Circle()
                                .fill(cell.sessionCount > 0 ? GymStyle.accent : Color.clear)
                                .frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(18)
        .glassCard()
    }
}

struct GymRecurringCard: View {
    let home: GymHome
    let todayIndex: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Esta semana").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(home.recurringDone)/\(home.recurringTotal)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(GymStyle.accent)
            }
            ProgressView(value: Double(home.recurringDone), total: Double(max(home.recurringTotal, 1)))
                .tint(GymStyle.accent)
            ForEach(home.recurring.sorted { $0.weekday < $1.weekday }) { item in
                HStack(spacing: 12) {
                    Image(systemName: icon(item.status))
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(color(item.status))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.subheadline.weight(.medium))
                        Text(subtitle(item)).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    if item.weekday == todayIndex && item.status == .pending {
                        Text("HOY").font(.caption2.weight(.bold)).foregroundStyle(GymStyle.accent)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding(18)
        .glassCard()
    }

    private func subtitle(_ item: GymRecurringItem) -> String {
        var parts = [weekdayNames[item.weekday], "\(item.exerciseCount) ejercicios"]
        if let avg = item.avgMinutes { parts.append("~\(avg) min") }
        return parts.joined(separator: " · ")
    }

    private func icon(_ status: RecurringStatus) -> String {
        switch status {
        case .done: return "checkmark.circle"
        case .skipped: return "minus.circle"
        case .pending: return "circle"
        }
    }

    private func color(_ status: RecurringStatus) -> Color {
        switch status {
        case .done: return GymStyle.done
        case .skipped: return GymStyle.skipped
        case .pending: return Palette.textSecondary
        }
    }
}

struct VolumeCard: View {
    let weeks: [WeekVolume]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Volumen semanal").font(.subheadline.weight(.semibold))
                Spacer()
                if let last = weeks.last {
                    Text("\(Int(last.volume).formatted()) kg")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
            Chart {
                ForEach(weeks) { week in
                    BarMark(x: .value("Semana", week.start), y: .value("Volumen", week.volume))
                        .foregroundStyle(GymStyle.accent)
                        .opacity(week.id == weeks.last?.id ? 1 : 0.5)
                        .cornerRadius(4)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 110)
        }
        .padding(18)
        .glassCard()
    }
}

struct HighlightsCard: View {
    let streak: Int
    let records: [RecordItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "flame.fill").foregroundStyle(GymStyle.accent)
                Text("Racha").font(.subheadline.weight(.light))
                Spacer()
                Text(streak == 1 ? "1 semana" : "\(streak) semanas")
                    .font(.subheadline.weight(.semibold))
            }
            if !records.isEmpty {
                Hairline()
                Text("Récords recientes").font(.caption).foregroundStyle(Palette.textSecondary)
                ForEach(records) { record in
                    HStack {
                        Text(record.exercise).font(.subheadline)
                        Spacer()
                        Text("\(format(record.weightKg)) kg × \(record.reps)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(format: "%.1f", value)
    }
}
#endif
