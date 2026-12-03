#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsWeekGoalCard: View {
    @ObservedObject var sessions: ReadsSessions
    @AppStorage("reads.goalMinutes") private var goalMinutes = 20
    @AppStorage("reads.goalDays") private var goalDays = 5
    @State private var weekOffset = 0
    @State private var editing = false

    private var calendar: Calendar {
        var value = Calendar.current
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }

    private var weekStart: Date {
        let today = calendar.startOfDay(for: Date())
        let interval = calendar.dateInterval(of: .weekOfYear, for: today)
        let base = interval?.start ?? today
        return calendar.date(byAdding: .day, value: weekOffset * 7, to: base) ?? base
    }

    private var days: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    private var secondsByDay: [Date: Int] {
        ReadingStats.summary(sessions: sessions.sessions, now: Date(), calendar: calendar).dailySeconds
    }

    var body: some View {
        let seconds = secondsByDay
        let goal = max(goalMinutes, 1) * 60
        let reached = days.filter { (seconds[$0] ?? 0) >= goal }.count
        let total = days.reduce(0) { $0 + (seconds[$1] ?? 0) }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                arrow("chevron.left", "Semana anterior") { weekOffset -= 1 }
                Spacer()
                Text(title)
                    .hubFont(\.subhead, weight: .medium)
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                arrow("chevron.right", "Semana siguiente") { weekOffset = min(weekOffset + 1, 0) }
                    .opacity(weekOffset < 0 ? 1 : 0.3)
                    .disabled(weekOffset >= 0)
            }
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    dayCell(index: index, day: day, seconds: seconds[day] ?? 0, goal: goal)
                }
            }
            summary(reached: reached, total: total)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
        .sheet(isPresented: $editing) { goalSheet }
    }

    private var title: String {
        if weekOffset == 0 { return "Esta semana" }
        if weekOffset == -1 { return "Semana pasada" }
        let end = days.last ?? weekStart
        return "\(weekStart.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func dayCell(index: Int, day: Date, seconds: Int, goal: Int) -> some View {
        let done = seconds >= goal
        let isToday = calendar.isDateInToday(day)
        let fraction = min(Double(seconds) / Double(goal), 1)
        return VStack(spacing: 6) {
            Text(["L", "M", "X", "J", "V", "S", "D"][index])
                .hubFont(\.caption2, weight: .medium)
                .foregroundStyle(Palette.textTertiary)
            ZStack {
                Circle().stroke(Palette.soft, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if done {
                    Circle().fill(Palette.accentFill).padding(3)
                }
                Text("\(calendar.component(.day, from: day))")
                    .hubFont(\.subhead, weight: isToday ? .bold : .medium, digits: true)
                    .foregroundStyle(done ? Palette.onAccentFill : (isToday ? Palette.textPrimary : Palette.textSecondary))
            }
            .frame(width: 40, height: 40)
            Text(seconds > 0 ? "\(max(seconds / 60, 1)) min" : " ")
                .hubFont(\.caption2, digits: true)
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide).day())): \(seconds / 60) minutos\(done ? ", objetivo cumplido" : "")")
    }

    private func summary(reached: Int, total: Int) -> some View {
        let met = reached >= goalDays
        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: met ? "checkmark.circle.fill" : "target")
                .foregroundStyle(met ? Palette.sage : Palette.textTertiary)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(reached) de \(goalDays) días")
                    .hubFont(\.subhead, weight: .semibold, digits: true)
                    .foregroundStyle(Palette.textPrimary)
                Text("\(ReadingStats.durationText(seconds: total)) · objetivo \(goalMinutes) min al día")
                    .hubFont(\.caption, digits: true)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            Button {
                Haptics.tap()
                editing = true
            } label: {
                Text("Objetivo")
                    .hubFont(\.footnote, weight: .semibold)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.soft))
            }
            .buttonStyle(.plain)
        }
    }

    private var goalSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Objetivo de lectura")
                .hubFont(\.headline, weight: .semibold)
                .padding(.top, 20)
            Stepper(value: $goalMinutes, in: 5...180, step: 5) {
                Text("Cada día: \(goalMinutes) min")
                    .hubFont(\.body, digits: true)
            }
            Stepper(value: $goalDays, in: 1...7) {
                Text("Cada semana: \(goalDays) \(goalDays == 1 ? "día" : "días")")
                    .hubFont(\.body, digits: true)
            }
            Text("Un día cuenta cuando llegas a los minutos del objetivo diario. La semana cuenta cuando llegas a los días del objetivo semanal. Se mide con la lectura hecha en esta app.")
                .hubFont(\.footnote)
                .foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .presentationDetents([.medium])
        .sheetSurface()
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .hubFont(\.footnote, weight: .medium)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
#endif
