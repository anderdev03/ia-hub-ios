#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

/// Cabecera de estadísticas: un periodo (semana, mes, año, todo) gobierna cifras, gráfico, libros y ritmo.
struct ReadsPeriodStatsView: View {
    @ObservedObject var sessions: ReadsSessions
    @ObservedObject var library: ReadsLibrary
    let streak: Int
    let onOpen: (Book) -> Void

    @AppStorage("reads.goalMinutes") private var goalMinutes = 20
    @AppStorage("reads.stats.period") private var periodRaw = StatsPeriod.week.rawValue
    @State private var offset = 0
    @State private var selected: Date?

    private var period: StatsPeriod { StatsPeriod(rawValue: periodRaw) ?? .week }

    private var calendar: Calendar {
        var value = Calendar.current
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        value.locale = Locale(identifier: "es_ES")
        return value
    }

    private var report: PeriodReport {
        PeriodStats.report(sessions: sessions.all, period: period, offset: offset, now: Date(), calendar: calendar)
    }

    var body: some View {
        let data = report
        VStack(alignment: .leading, spacing: 22) {
            periodPicker
            if period != .all { navigator(data) }
            hero(data)
            chart(data)
            booksSection(data)
            rhythm(data)
        }
    }

    // MARK: Periodo

    private var periodPicker: some View {
        HStack(spacing: 8) {
            ForEach(StatsPeriod.allCases, id: \.self) { value in
                SoftChip(title: value.label, selected: value == period) {
                    Haptics.selection()
                    periodRaw = value.rawValue
                    offset = 0
                    selected = nil
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func navigator(_ data: PeriodReport) -> some View {
        MonthBar(
            title: title(data),
            canGoForward: offset < 0,
            onBack: { offset -= 1; selected = nil },
            onForward: { offset = min(offset + 1, 0); selected = nil }
        )
    }

    private func title(_ data: PeriodReport) -> String {
        let last = calendar.date(byAdding: .day, value: -1, to: data.end) ?? data.end
        switch period {
        case .week:
            if offset == 0 { return "Esta semana" }
            if offset == -1 { return "Semana pasada" }
            return "\(data.start.formatted(.dateTime.day().month(.abbreviated))) – \(last.formatted(.dateTime.day().month(.abbreviated)))"
        case .month:
            return data.start.formatted(.dateTime.month(.wide).year()).capitalized
        case .year:
            return data.start.formatted(.dateTime.year())
        case .all:
            return "Todo el tiempo"
        }
    }

    // MARK: Cifra principal

    private func hero(_ data: PeriodReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(ReadingStats.durationText(seconds: data.seconds))
                    .hubFont(\.title, weight: .bold, digits: true)
                    .foregroundStyle(Palette.textPrimary)
                comparison(data)
            }
            HStack(spacing: 10) {
                mini("Días leídos", "\(data.readingDays)")
                mini("Sesión media", data.sessionCount == 0 ? "–" : ReadingStats.durationText(seconds: data.averageSessionSeconds))
                mini("Racha", "\(streak) \(streak == 1 ? "día" : "días")")
            }
        }
    }

    @ViewBuilder
    private func comparison(_ data: PeriodReport) -> some View {
        if let delta = data.deltaSeconds, let previous = data.previousSeconds {
            let same = delta == 0
            let up = delta > 0
            HStack(spacing: 4) {
                Image(systemName: same ? "equal" : (up ? "arrow.up.right" : "arrow.down.right"))
                    .hubFont(\.caption, weight: .semibold)
                Text(same ? "Igual que \(period.previousLabel)" : "\(ReadingStats.durationText(seconds: abs(delta))) \(up ? "más" : "menos") que \(period.previousLabel)")
                    .hubFont(\.footnote, digits: true)
            }
            .foregroundStyle(same || previous == 0 && data.seconds == 0 ? Palette.textTertiary : (up ? Palette.sage : Palette.textSecondary))
        } else if period == .all, let best = data.bestDay {
            Text("Tu mejor día: \(ReadingStats.durationText(seconds: best.seconds)) el \(best.date.formatted(.dateTime.day().month(.abbreviated).year()))")
                .hubFont(\.footnote, digits: true)
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func mini(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).hubFont(\.caption2).foregroundStyle(Palette.textTertiary).lineLimit(1)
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

    // MARK: Gráfico

    private func chart(_ data: PeriodReport) -> some View {
        let peak = max(data.buckets.map(\.seconds).max() ?? 0, period == .week || period == .month ? goalMinutes * 60 : 60, 60)
        let showGoal = (period == .week || period == .month) && data.bucketsAreDays
        let chosen = data.buckets.first { $0.start == selected }
        return VStack(alignment: .leading, spacing: 10) {
            CaptionLabel(text: period == .all ? "Evolución" : "Por \(data.bucketsAreDays ? "día" : "mes")")
            chosenDetail(chosen, data)
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: data.buckets.count > 20 ? 2 : 5) {
                    ForEach(data.buckets) { bucket in
                        let isSelected = bucket.start == selected
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(bucket.seconds > 0 ? (isSelected ? Palette.textPrimary : Palette.accent) : Palette.soft)
                                .frame(height: max(CGFloat(bucket.seconds) / CGFloat(peak) * 110, 4))
                            if data.buckets.count <= 12 {
                                Text(axisLabel(bucket.start))
                                    .hubFont(\.caption2)
                                    .foregroundStyle(isSelected ? Palette.textPrimary : Palette.textTertiary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Haptics.selection()
                            selected = isSelected ? nil : bucket.start
                        }
                    }
                }
                if showGoal {
                    let lift = CGFloat(goalMinutes * 60) / CGFloat(peak) * 110 + 18
                    Rectangle()
                        .fill(Palette.sage.opacity(0.55))
                        .frame(height: 1)
                        .offset(y: -lift)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 140, alignment: .bottom)
            if showGoal {
                Text("Línea verde: objetivo de \(goalMinutes) min al día")
                    .hubFont(\.caption2)
                    .foregroundStyle(Palette.textTertiary)
            }
        }
    }

    @ViewBuilder
    private func chosenDetail(_ bucket: StatsBucket?, _ data: PeriodReport) -> some View {
        if let bucket {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(bucketTitle(bucket, data)) · \(ReadingStats.durationText(seconds: bucket.seconds))")
                    .hubFont(\.subhead, weight: .semibold, digits: true)
                    .foregroundStyle(Palette.textPrimary)
                if bucket.books.isEmpty {
                    Text("Sin lectura").hubFont(\.caption).foregroundStyle(Palette.textTertiary)
                } else {
                    Text(bucket.books.prefix(3).map { "\(library.state.book(id: $0.bookID)?.title ?? "Libro") (\(ReadingStats.durationText(seconds: $0.seconds)))" }.joined(separator: " · "))
                        .hubFont(\.caption, digits: true)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(2)
                }
            }
        } else {
            Text("Toca una barra para ver qué leíste")
                .hubFont(\.caption)
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func bucketTitle(_ bucket: StatsBucket, _ data: PeriodReport) -> String {
        if data.bucketsAreDays { return bucket.start.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)).capitalized }
        return bucket.start.formatted(period == .all && data.buckets.count > 24 ? .dateTime.year() : .dateTime.month(.wide).year()).capitalized
    }

    private func axisLabel(_ date: Date) -> String {
        switch period {
        case .week:
            return ["L", "M", "X", "J", "V", "S", "D"][(calendar.component(.weekday, from: date) + 5) % 7]
        case .month:
            return "\(calendar.component(.day, from: date))"
        case .year:
            return String(date.formatted(.dateTime.month(.abbreviated)).prefix(3))
        case .all:
            return date.formatted(.dateTime.year(.twoDigits))
        }
    }

    // MARK: Libros

    @ViewBuilder
    private func booksSection(_ data: PeriodReport) -> some View {
        if !data.books.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                CaptionLabel(text: "Libros del periodo")
                ForEach(data.books.prefix(8)) { share in
                    bookRow(share)
                }
            }
        }
    }

    @ViewBuilder
    private func bookRow(_ share: BookShare) -> some View {
        let book = library.state.book(id: share.bookID)
        let row = HStack(spacing: 12) {
            if let book {
                BookCoverView(book: book, library: library)
                    .frame(width: 34)
            } else {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Palette.soft)
                    .frame(width: 34, height: 51)
                    .overlay {
                        Image(systemName: "book.closed")
                            .font(.system(size: 14, weight: .light))
                            .foregroundStyle(Palette.textTertiary)
                    }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(book?.title ?? library.state.knownTitle(for: share.bookID) ?? "Libro")
                        .hubFont(\.subhead, weight: .medium)
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(ReadingStats.durationText(seconds: share.seconds))
                        .hubFont(\.subhead, digits: true)
                        .foregroundStyle(Palette.textSecondary)
                }
                ProgressBar(value: share.fraction, tint: Palette.accent)
                Text("\(Int((share.fraction * 100).rounded())) % del tiempo")
                    .hubFont(\.caption2, digits: true)
                    .foregroundStyle(Palette.textTertiary)
            }
        }
        if let book {
            Button {
                Haptics.tap()
                onOpen(book)
            } label: { row }
            .buttonStyle(.plain)
        } else {
            row
        }
    }

    // MARK: Ritmo

    @ViewBuilder
    private func rhythm(_ data: PeriodReport) -> some View {
        if data.seconds > 0 {
            VStack(alignment: .leading, spacing: 16) {
                CaptionLabel(text: "Tu ritmo")
                if let part = PeriodStats.dominantPartOfDay(hourly: data.hourly) {
                    Text("Lees sobre todo \(part)")
                        .hubFont(\.subhead, weight: .medium)
                        .foregroundStyle(Palette.textPrimary)
                }
                hourStrip(data.hourly)
                weekdayBars(data.weekday)
                HStack(spacing: 10) {
                    mini("Sesión más larga", ReadingStats.durationText(seconds: data.longestSessionSeconds))
                    mini("Sesiones", "\(data.sessionCount)")
                    if let best = data.bestDay {
                        mini("Mejor día", ReadingStats.durationText(seconds: best.seconds))
                    }
                }
            }
        }
    }

    private func hourStrip(_ hourly: [Int]) -> some View {
        let peak = max(hourly.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<24, id: \.self) { hour in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(hourly[hour] > 0 ? Palette.accent.opacity(0.35 + 0.65 * Double(hourly[hour]) / Double(peak)) : Palette.soft)
                        .frame(height: max(CGFloat(hourly[hour]) / CGFloat(peak) * 44, 3))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 46, alignment: .bottom)
            HStack {
                ForEach(["0 h", "6 h", "12 h", "18 h", "24 h"], id: \.self) { label in
                    Text(label).hubFont(\.caption2, digits: true).foregroundStyle(Palette.textTertiary)
                    if label != "24 h" { Spacer() }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lectura por hora del día")
    }

    private func weekdayBars(_ values: [Int]) -> some View {
        let peak = max(values.max() ?? 0, 1)
        let best = values.enumerated().max { $0.element < $1.element }?.offset ?? 0
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(0..<7, id: \.self) { index in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(values[index] > 0 ? (index == best ? Palette.accent : Palette.accent.opacity(0.45)) : Palette.soft)
                        .frame(height: max(CGFloat(values[index]) / CGFloat(peak) * 44, 4))
                    Text(["L", "M", "X", "J", "V", "S", "D"][index])
                        .hubFont(\.caption2, weight: index == best ? .semibold : .regular)
                        .foregroundStyle(index == best ? Palette.textPrimary : Palette.textTertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 70, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lectura por día de la semana")
    }
}
#endif
