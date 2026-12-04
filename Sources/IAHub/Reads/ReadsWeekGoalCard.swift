#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsWeekGoalCard: View {
    @ObservedObject var sessions: ReadsSessions
    @ObservedObject var library: ReadsLibrary
    @AppStorage("reads.goalMinutes") private var goalMinutes = 20
    @AppStorage("reads.goalDays") private var goalDays = 5
    @State private var weekOffset = 0
    @State private var editing = false
    @State private var picked: PickedDay?

    private struct PickedDay: Identifiable {
        let day: Date
        var id: Date { day }
    }

    private var calendar: Calendar {
        var value = Calendar.current
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }

    private let maxWeeksBack = 52

    private func weekStart(_ offset: Int) -> Date {
        let today = calendar.startOfDay(for: Date())
        let interval = calendar.dateInterval(of: .weekOfYear, for: today)
        let base = interval?.start ?? today
        return calendar.date(byAdding: .day, value: offset * 7, to: base) ?? base
    }

    private func days(_ offset: Int) -> [Date] {
        let start = weekStart(offset)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private var days: [Date] { days(weekOffset) }

    private var secondsByDay: [Date: Int] {
        ReadingStats.summary(sessions: sessions.all, now: Date(), calendar: calendar).dailySeconds
    }

    var body: some View {
        let seconds = secondsByDay
        let goal = max(goalMinutes, 1) * 60
        let reached = days.filter { (seconds[$0] ?? 0) >= goal }.count
        let total = days.reduce(0) { $0 + (seconds[$1] ?? 0) }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                hint("chevron.left", visible: weekOffset > -maxWeeksBack)
                Spacer()
                Text(title)
                    .hubFont(\.subhead, weight: .medium)
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                hint("chevron.right", visible: weekOffset < 0)
            }
            TabView(selection: $weekOffset) {
                ForEach(-maxWeeksBack...0, id: \.self) { offset in
                    HStack(spacing: 0) {
                        ForEach(Array(days(offset).enumerated()), id: \.offset) { index, day in
                            dayCell(index: index, day: day, seconds: seconds[day] ?? 0, goal: goal)
                        }
                    }
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 92)
            summary(reached: reached, total: total)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $editing) { goalSheet }
        .sheet(item: $picked) { item in daySheet(item.day) }
    }

    private var title: String {
        if weekOffset == 0 { return "Esta semana" }
        if weekOffset == -1 { return "Semana pasada" }
        let end = days.last ?? weekStart(weekOffset)
        return "\(weekStart(weekOffset).formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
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
        .contentShape(Rectangle())
        .onTapGesture {
            guard seconds > 0 else { return }
            Haptics.selection()
            picked = PickedDay(day: day)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(seconds > 0 ? .isButton : [])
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

    private func daySheet(_ day: Date) -> some View {
        let items = ReadingStats.sessions(on: day, from: sessions.all, calendar: calendar)
        let total = items.reduce(0) { $0 + $1.seconds }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized)
                    .hubFont(\.headline, weight: .semibold)
                Text("\(ReadingStats.durationText(seconds: total)) leídos")
                    .hubFont(\.footnote, digits: true)
                    .foregroundStyle(Palette.textSecondary)
            }
            .padding(.top, 20)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(library.state.book(id: item.bookID)?.title ?? "Libro")
                                    .hubFont(\.subhead, weight: .medium)
                                    .lineLimit(2)
                                Text(timeRange(item))
                                    .hubFont(\.caption, digits: true)
                                    .foregroundStyle(Palette.textTertiary)
                            }
                            Spacer(minLength: 8)
                            Text(ReadingStats.durationText(seconds: item.seconds))
                                .hubFont(\.subhead, digits: true)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .padding(.vertical, 10)
                        if item.id != items.last?.id { Hairline() }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.fraction(0.4), .medium])
        .sheetSurface()
    }

    private func timeRange(_ item: ReadingSession) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: item.startedAt))–\(formatter.string(from: item.endedAt))"
    }

    private func hint(_ symbol: String, visible: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .regular))
            .foregroundStyle(Palette.textTertiary.opacity(0.45))
            .frame(width: 14, height: 24)
            .opacity(visible ? 1 : 0)
            .accessibilityHidden(true)
    }
}
#endif
