#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsStatsView: View {
    @ObservedObject var sessions: ReadsSessions
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sync: ReadsSync
    var embedded = false
    var onClose: (() -> Void)?
    var onOpen: ((Book) -> Void)?

    @State private var overview: StatsOverview?
    @State private var loadedServer = false
    @State private var month = Date()
    @State private var selectedDay: Date?
    @State private var activity: ServerActivity?
    @State private var serverTitles: [String: String] = [:]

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
        ReadingStats.summary(sessions: sessions.all, now: Date(), calendar: calendar, extraReadingDays: serverDays)
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 22) {
            ReadsPeriodStatsView(sessions: sessions, library: library, streak: summary.currentStreak) { onOpen?($0) }
            calendarSection
            dayDetail
            serverSection
        }
    }

    var body: some View {
        if embedded {
            ZStack {
                HubBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ReadsPageHeader(title: "Estadísticas", onClose: onClose) {}
                        sections
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 1100)
                    .frame(maxWidth: .infinity)
                }
                .refreshable { await loadServer() }
            }
            .task { await loadServer() }
        } else {
            SheetContainer(title: "Estadísticas", headless: true) {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Estadísticas").pageTitleStyle()
                    sections
                }
            }
            .sheetSurface()
            .task { await loadServer() }
        }
    }

    private func loadServer() async {
        guard sync.isConfigured, let client = sync.client() else {
            loadedServer = true
            return
        }
        overview = try? await client.fetchStatsOverview()
        activity = try? await client.fetchActivity()
        if let documents = try? await client.listDocuments(limit: 500) {
            var titles = [String: String]()
            for item in documents { if let title = item.title, !title.isEmpty { titles[item.document] = title } }
            serverTitles = titles
        }
        loadedServer = true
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
        let selected = selectedDay.map { calendar.isDate($0, inSameDayAs: day.date) } ?? false
        return Button {
            Haptics.selection()
            selectedDay = selected ? nil : day.date
        } label: { cellLabel(day, number: number, selected: selected) }
        .buttonStyle(.plain)
        .accessibilityLabel("Día \(number)")
    }

    private func cellLabel(_ day: CalendarDay, number: Int, selected: Bool) -> some View {
        Text("\(number)")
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
                    .strokeBorder(selected ? Palette.textPrimary : (day.isToday ? Palette.accent : Color.clear), lineWidth: selected ? 2 : 1.5)
            )
            .contentShape(Rectangle())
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

    private func bookTitle(_ document: String, bookID: String? = nil) -> String {
        if let bookID, let book = library.state.book(id: bookID) { return book.title }
        if let book = library.state.book(id: document) { return book.title }
        return serverTitles[document] ?? "Libro sin título"
    }

    @ViewBuilder
    private var dayDetail: some View {
        if let day = selectedDay {
            let local = ReadingStats.sessions(on: day, from: sessions.all, calendar: calendar)
            let server = activity?.days[ReadingStats.dayKey(day, calendar: calendar)]
            VStack(alignment: .leading, spacing: 10) {
                CaptionLabel(text: dayTitle(day))
                if local.isEmpty && (server?.books.isEmpty ?? true) {
                    Text(serverDays.contains(calendar.startOfDay(for: day))
                        ? "Leíste este día en otro dispositivo, sin más detalle."
                        : "No hay lectura registrada este día.")
                        .hubFont(\.subhead)
                        .foregroundStyle(Palette.textSecondary)
                }
                if !local.isEmpty {
                    Text("En este dispositivo")
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                    ForEach(local) { item in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(bookTitle(item.document, bookID: item.bookID)).hubFont(\.subhead).lineLimit(1)
                                Text(timeRange(item)).hubFont(\.caption2, digits: true).foregroundStyle(Palette.textTertiary)
                            }
                            Spacer(minLength: 8)
                            Text(ReadingStats.durationText(seconds: item.seconds))
                                .hubFont(\.subhead, digits: true)
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                }
                if let server, !server.books.isEmpty {
                    Text("En el servidor (todos los dispositivos)")
                        .hubFont(\.caption2)
                        .foregroundStyle(Palette.textTertiary)
                    ForEach(server.books, id: \.document) { item in
                        HStack(alignment: .firstTextBaseline) {
                            Text(bookTitle(item.document)).hubFont(\.subhead).lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(PercentFormat.text(item.from, decimals: 0)) → \(PercentFormat.text(item.to, decimals: 0))")
                                .hubFont(\.subhead, digits: true)
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .softFill(radius: 14)
        }
    }

    private func dayTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "EEEE, d 'de' MMMM"
        return formatter.string(from: date)
    }

    private func timeRange(_ item: ReadingSession) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: item.startedAt))–\(formatter.string(from: item.endedAt))"
    }

    @ViewBuilder
    @ViewBuilder
    private var serverSection: some View {
        if let overview {
            DisclosureGroup {
              VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    tile("Terminados en la app", "\(library.state.books.filter { $0.status == .finished }.count)")
                    tile("Terminados (servidor)", "\(overview.booksFinished)")
                    tile("Terminados este año", "\(overview.finishedThisYear)")
                }
                Text("El servidor solo cuenta como terminado un libro cuyo progreso llegó al 98 % mientras usabas este servidor, o que marques como terminado. Los libros que acabaste antes no cuentan.")
                    .hubFont(\.caption)
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    tile("Páginas leídas", "\(overview.pagesRead)")
                    tile("Racha máxima", "\(overview.longestStreak) días")
                    tile("Tiempo total", ReadingStats.durationText(seconds: overview.seconds))
                }
              }
              .padding(.top, 10)
            } label: {
                CaptionLabel(text: "Detalles del servidor (KOReader y otros dispositivos)")
            }
            .tint(Palette.textTertiary)
        } else if loadedServer && sync.isConfigured {
            Text("El servidor aún no tiene estadísticas. Instala el plugin de KOReader para subir las del Kindle.")
                .hubFont(\.footnote)
                .foregroundStyle(Palette.textSecondary)
        }
    }
}
#endif
