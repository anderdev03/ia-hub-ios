#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit

private func dayTitle(_ key: String) -> String {
    guard let day = Day(key: key) else { return key }
    let names = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
    return "\(names[day.weekdayMondayFirst]) \(day.day) \(Day.shortMonthNames[day.month - 1])"
}

struct SessionDetailBody: View {
    let detail: SessionDetail
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !compact {
                HStack(alignment: .top, spacing: 0) {
                    stat("Fecha", dayTitle(detail.day))
                    stat("Hora", detail.time)
                    stat("Duración", detail.durationSeconds.map(GymFormat.duration) ?? "—")
                    stat("Volumen", "\(detail.volume.formatted()) kg")
                }
            } else {
                Text("\(detail.durationSeconds.map(GymFormat.duration) ?? "—") · \(detail.volume.formatted()) kg")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
            }
            ForEach(detail.exercises) { exercise in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(exercise.name).font(.system(size: 15, weight: .medium))
                            Text("\(CatalogFilter.label(exercise.category)) · \(exercise.equipment)")
                                .font(.caption)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        Spacer()
                        Text("\(exercise.doneCount)/\(exercise.sets.count)")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.textTertiary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Palette.soft))
                    }
                    ForEach(exercise.sets) { set in
                        HStack(spacing: 14) {
                            Text("S\(set.number)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.textTertiary)
                                .frame(width: 28, alignment: .leading)
                            Text("\(GymText.kg(set.weightKg)) kg").monospacedDigit().frame(width: 80, alignment: .trailing)
                            Text("\(set.reps) reps").monospacedDigit().frame(width: 72, alignment: .trailing)
                            if set.completed && set.isRecord {
                                Image(systemName: "medal").font(.system(size: 14, weight: .light)).foregroundStyle(GymStyle.record)
                            }
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 14))
                        .opacity(set.completed ? 1 : 0.45)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(compact ? Palette.soft : Color.clear))
                if !compact && exercise.id != detail.exercises.last?.id { Hairline() }
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CaptionLabel(text: label)
            Text(value).font(.system(size: 14, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SessionDetailSheet: View {
    let repository: GymRepository
    let id: String
    let today: Day
    @State private var detail: SessionDetail?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(detail?.routineName ?? "Entrenamiento")
                    .pageTitleStyle(size: 26)
                    .frame(maxWidth: .infinity, alignment: .center)
                if let detail {
                    SessionDetailBody(detail: detail)
                } else if failed {
                    Text("No se pudo cargar el entrenamiento.").font(.subheadline).foregroundStyle(Palette.textSecondary)
                } else {
                    SkeletonCard(height: 260)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, 30)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .task {
            if let value = try? await repository.sessionDetail(id: id, today: today) {
                withAnimation(.easeInOut(duration: 0.25)) { detail = value }
            } else {
                failed = true
            }
        }
    }
}

struct DaySessionsSheet: View {
    let repository: GymRepository
    let day: String
    let sessions: [CalendarSession]
    let today: Day
    let onOpen: (String) -> Void
    @State private var details: [String: SessionDetail] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(dayTitle(day).prefix(1).uppercased() + dayTitle(day).dropFirst())
                    .pageTitleStyle(size: 24)
                    .frame(maxWidth: .infinity, alignment: .center)
                ForEach(sessions) { session in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(session.routineName ?? "Entrenamiento libre").font(.system(size: 17, weight: .semibold))
                            Spacer()
                            Button {
                                Haptics.tap()
                                onOpen(session.id)
                            } label: {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 14, weight: .light))
                                    .foregroundStyle(Palette.accent)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Palette.soft))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Ver detalle")
                        }
                        if let detail = details[session.id] {
                            SessionDetailBody(detail: detail, compact: true)
                        } else {
                            SkeletonCard(height: 120)
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, 30)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .task {
            for session in sessions {
                if let value = try? await repository.sessionDetail(id: session.id, today: today) {
                    withAnimation(.easeInOut(duration: 0.25)) { details[session.id] = value }
                }
            }
        }
    }
}

struct WeekCalendarCard: View {
    let sessions: [CalendarSession]
    let today: Day
    let onPick: (String) -> Void

    @State private var index = 0
    @State private var monthOpen = false

    private var byDay: [String: Int] {
        var map: [String: Int] = [:]
        for s in sessions { map[String(s.day.prefix(10)), default: 0] += 1 }
        return map
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                arrow("chevron.left", "Semana anterior") { move(-1) }
                Spacer()
                Button {
                    Haptics.tap()
                    monthOpen = true
                } label: {
                    Text(WeekStrip.title(index: index, today: today))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Abrir calendario mensual")
                Spacer()
                arrow("chevron.right", "Semana siguiente") { move(1) }
            }
            TabView(selection: $index) {
                ForEach(-WeekStrip.weeksBack...WeekStrip.weeksForward, id: \.self) { week in
                    weekRow(week).tag(week)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 78)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .glassCard()
        .sheet(isPresented: $monthOpen) {
            MonthSheet(sessions: sessions, today: today, initial: WeekStrip.start(index: index, today: today)) { day in
                monthOpen = false
                withAnimation(.easeInOut(duration: 0.25)) {
                    index = max(-WeekStrip.weeksBack, min(WeekStrip.weeksForward, WeekStrip.index(of: day, today: today)))
                }
                if (byDay[day.key] ?? 0) > 0 { onPick(day.key) }
            }
        }
    }

    private func move(_ delta: Int) {
        Haptics.selection()
        withAnimation(.easeInOut(duration: 0.25)) {
            index = max(-WeekStrip.weeksBack, min(WeekStrip.weeksForward, index + delta))
        }
    }

    private func weekRow(_ week: Int) -> some View {
        let start = WeekStrip.start(index: week, today: today)
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let day = start.adding(days: i)
                let done = (byDay[day.key] ?? 0) > 0
                let isToday = day == today
                Button {
                    if done {
                        Haptics.tap()
                        onPick(day.key)
                    }
                } label: {
                    VStack(spacing: 5) {
                        Text(MonthGrid.weekdayLabels[i]).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.textTertiary)
                        Text("\(day.day)")
                            .font(.system(size: 15, weight: isToday ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(isToday ? GymStyle.onFill : Palette.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(isToday ? GymStyle.fill : Color.clear))
                        Circle().fill(done ? GymStyle.accent : Color.clear).frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(done)
            }
        }
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct MonthSheet: View {
    let sessions: [CalendarSession]
    let today: Day
    let initial: Day
    let onPick: (Day) -> Void

    @State private var offset = 0

    private var month: Day { initial.firstOfMonth(offset: offset) }

    var body: some View {
        let weeks = MonthGrid.weeks(month: month, today: today, sessions: sessions)
        FormSheet {
            HStack {
                step("chevron.left", "Mes anterior") { offset -= 1 }
                Spacer()
                Text(MonthGrid.title(for: month)).font(.system(size: 16, weight: .semibold))
                Spacer()
                step("chevron.right", "Mes siguiente") { offset += 1 }
            }
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(Array(MonthGrid.weekdayLabels.enumerated()), id: \.offset) { _, label in
                        Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.textTertiary).frame(maxWidth: .infinity)
                    }
                }
                ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(week) { cell in
                            Button {
                                Haptics.tap()
                                onPick(cell.day)
                            } label: {
                                VStack(spacing: 3) {
                                    Text("\(cell.day.day)")
                                        .font(.system(size: 14, weight: cell.isToday ? .bold : .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(
                                            cell.isToday ? GymStyle.onFill
                                                : (cell.inMonth ? Palette.textPrimary : Palette.textTertiary.opacity(0.4))
                                        )
                                        .frame(width: 32, height: 32)
                                        .background(Circle().fill(cell.isToday ? GymStyle.fill : Color.clear))
                                    Circle().fill(cell.sessionCount > 0 ? GymStyle.accent : Color.clear).frame(width: 4, height: 4)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: offset)
        }
    }

    private func step(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
#endif
