#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsStatsView: View {
    @ObservedObject var sessions: ReadsSessions
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sync: ReadsSync

    @State private var overview: StatsOverview?
    @State private var loadedServer = false
    @State private var month = Date()

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        calendar.locale = Locale(identifier: "es_ES")
        return calendar
    }

    private var serverDays: Set<Date> {
        overview?.readingDates(calendar: calendar) ?? []
    }

    private var summary: StatsSummary {
        ReadingStats.summary(sessions: sessions.sessions, now: Date(), calendar: calendar, extraReadingDays: serverDays)
    }

    var body: some View {
        SheetContainer(title: "Estadísticas", headless: true) {
            VStack(alignment: .leading, spacing: 22) {
                Text("Estadísticas").pageTitleStyle()
                tiles
                recentDays
                calendarSection
                topBooks
                serverSection
            }
        }
        .sheetSurface()
        .task { await loadServer() }
    }

    private func loadServer() async {
        guard sync.isConfigured, let client = sync.client() else {
            loadedServer = true
            return
        }
        overview = try? await client.fetchStatsOverview()
        loadedServer = true
    }

    private var tiles: some View {
        let data = summary
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                tile("Hoy", ReadingStats.durationText(seconds: data.todaySeconds))
                tile("Esta semana", ReadingStats.durationText(seconds: data.weekSeconds))
                tile("Racha", "\(data.currentStreak) \(data.currentStreak == 1 ? "día" : "días")")
            }
            HStack(spacing: 10) {
                tile("Este mes", ReadingStats.durationText(seconds: data.monthSeconds))
                tile("Total", ReadingStats.durationText(seconds: data.totalSeconds))
                tile("Días leídos", "\(data.readingDays)")
            }
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .hubFont(\.caption2)
                .foregroundStyle(Palette.textTertiary)
                .lineLimit(1)
            Text(value)
                .hubFont(\.subhead, weight: .semibold, digits: true)
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softFill(radius: 14)
    }

    private var recentDays: some View {
        let data = summary
        let today = calendar.startOfDay(for: Date())
        let days: [Date] = (0..<14).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let peak = max(days.map { data.dailySeconds[$0] ?? 0 }.max() ?? 0, 60)
        return VStack(alignment: .leading, spacing: 8) {
            CaptionLabel(text: "Últimos 14 días")
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(days, id: \.self) { day in
                    let seconds = data.dailySeconds[day] ?? 0
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(seconds > 0 ? Palette.accent : Palette.soft)
                            .frame(height: max(CGFloat(seconds) / CGFloat(peak) * 70, 4))
                        Text(weekdayLetter(day))
                            .hubFont(\.caption2)
                            .foregroundStyle(day == today ? Palette.accent : Palette.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 96, alignment: .bottom)
        }
    }

    private func weekdayLetter(_ date: Date) -> String {
        let symbols = ["D", "L", "M", "X", "J", "V", "S"]
        return symbols[calendar.component(.weekday, from: date) - 1]
    }

    private var calendarSection: some View {
        let data = summary
        let grid = ReadingStats.monthGrid(
            month: month,
            dailySeconds: data.dailySeconds,
            extraDays: serverDays,
            now: Date(),
            calendar: calendar
        )
        let isCurrent = calendar.isDate(month, equalTo: Date(), toGranularity: .month)
        return VStack(alignment: .leading, spacing: 10) {
            CaptionLabel(text: "Calendario de lectura")
            MonthBar(
                title: monthTitle(month),
                canGoForward: !isCurrent,
                onBack: { shiftMonth(-1) },
                onForward: { shiftMonth(1) }
            )
            HStack(spacing: 4) {
                ForEach(["L", "M", "X", "J", "V", "S", "D"], id: \.self) { letter in
                    Text(letter)
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 4) {
                ForEach(grid.indices, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(grid[row]) { day in cell(day) }
                    }
                }
            }
            legend
        }
    }

    private func cell(_ day: CalendarDay) -> some View {
        let number = calendar.component(.day, from: day.date)
        return Text("\(number)")
            .hubFont(\.caption2, weight: day.isToday ? .semibold : .regular, digits: true)
            .foregroundStyle(day.intensity >= 3 ? Palette.onAccentFill : (day.inMonth ? Palette.textPrimary : Palette.textTertiary.opacity(0.5)))
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(heat(day.intensity).opacity(day.inMonth ? 1 : 0.4))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(day.isToday ? Palette.accent : Color.clear, lineWidth: 1.5)
            )
    }

    private func heat(_ level: Int) -> Color {
        switch level {
        case 0: return Palette.soft
        case 1: return Palette.accent.opacity(0.22)
        case 2: return Palette.accent.opacity(0.42)
        case 3: return Palette.accent.opacity(0.7)
        default: return Palette.accent
        }
    }

    private var legend: some View {
        HStack(spacing: 6) {
            Text("Menos").hubFont(\.caption2).foregroundStyle(Palette.textTertiary)
            ForEach(0..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(heat(level))
                    .frame(width: 14, height: 14)
            }
            Text("Más").hubFont(\.caption2).foregroundStyle(Palette.textTertiary)
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date).capitalized
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: month) { month = next }
    }

    @ViewBuilder
    private var topBooks: some View {
        let books = summary.books.prefix(5)
        if !books.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                CaptionLabel(text: "Libros con más tiempo")
                ForEach(Array(books), id: \.bookID) { entry in
                    HStack {
                        Text(library.state.book(id: entry.bookID)?.title ?? "Libro")
                            .hubFont(\.subhead)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(ReadingStats.durationText(seconds: entry.seconds))
                            .hubFont(\.subhead, digits: true)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Hairline()
                }
            }
        }
    }

    @ViewBuilder
    private var serverSection: some View {
        if let overview {
            VStack(alignment: .leading, spacing: 10) {
                CaptionLabel(text: "Servidor (KOReader y otros dispositivos)")
                HStack(spacing: 10) {
                    tile("Libros terminados", "\(overview.booksFinished)")
                    tile("Este año", "\(overview.finishedThisYear)")
                    tile("Páginas leídas", "\(overview.pagesRead)")
                }
                HStack(spacing: 10) {
                    tile("Racha máxima", "\(overview.longestStreak) días")
                    tile("Días de lectura", "\(overview.readingDays)")
                    tile("Tiempo total", ReadingStats.durationText(seconds: overview.seconds))
                }
            }
        } else if loadedServer && sync.isConfigured {
            Text("El servidor aún no tiene estadísticas. Instala el plugin de KOReader para subir las del Kindle.")
                .hubFont(\.footnote)
                .foregroundStyle(Palette.textSecondary)
        }
    }
}
#endif
