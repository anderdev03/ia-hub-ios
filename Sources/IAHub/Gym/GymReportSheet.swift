#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit

@MainActor
final class GymReportModel: ObservableObject {
    @Published private(set) var month: String
    @Published private(set) var report: GymMonthlyReport?
    @Published private(set) var failed = false

    let today: Day
    private let repository: GymRepository
    private var cache: [String: GymMonthlyReport] = [:]

    init(repository: GymRepository, today: Day = Day.today()) {
        self.repository = repository
        self.today = today
        month = ReportMonth.current(today: today)
    }

    var canGoForward: Bool { ReportMonth.canGoForward(month, today: today) }

    func shift(_ delta: Int) async {
        if delta > 0 && !canGoForward { return }
        month = ReportMonth.shift(month, by: delta)
        await load()
    }

    func load() async {
        let key = month
        failed = false
        if let cached = cache[key] {
            report = cached
            return
        }
        report = nil
        do {
            let value = try await repository.monthlyReport(month: key)
            cache[key] = value
            if key == month { withAnimation(.easeInOut(duration: 0.2)) { report = value } }
        } catch {
            if key == month { failed = true }
        }
    }
}

struct GymReportSheet: View {
    @StateObject private var model: GymReportModel
    @State private var allRecords = false

    init(repository: GymRepository) {
        _model = StateObject(wrappedValue: GymReportModel(repository: repository))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                monthBar
                content
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
        .task { await model.load() }
    }

    private var monthBar: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            stepper("chevron.left", label: "Mes anterior", enabled: true) { await model.shift(-1) }
            Text(ReportMonth.label(model.month))
                .font(.system(size: 14, weight: .medium))
                .frame(minWidth: 140)
                .multilineTextAlignment(.center)
            stepper("chevron.right", label: "Mes siguiente", enabled: model.canGoForward) { await model.shift(1) }
            Spacer(minLength: 0)
        }
    }

    private func stepper(_ symbol: String, label: String, enabled: Bool, action: @escaping () async -> Void) -> some View {
        Button {
            Haptics.selection()
            allRecords = false
            Task { await action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.soft))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var content: some View {
        if let report = model.report, report.month == model.month {
            if report.isEmpty {
                Text(GymMonthlyReport.emptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(Palette.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                summary(report)
            }
        } else if model.failed {
            Text("No se pudo cargar el reporte")
                .font(.subheadline)
                .foregroundStyle(Palette.rose)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else {
            ReportSkeleton()
        }
    }

    private func summary(_ report: GymMonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                ReportStatLine(stats: report.stats(today: model.today))
                Text(report.daysText)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.horizontal, 4)
                if let note = report.deltaNote(today: model.today) {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                        .padding(.horizontal, 4)
                }
            }
            if !report.records.isEmpty { records(report) }
            if !report.muscles.isEmpty { muscles(report) }
        }
    }

    private func records(_ report: GymMonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Hairline()
            CaptionLabel(text: "Récords del mes").padding(.horizontal, 4).padding(.top, 14)
            FlatList(report.visibleRecords(all: allRecords)) { record in
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.exerciseName).font(.system(size: 14, weight: .medium)).lineLimit(1)
                        Text(record.subtitle).font(.system(size: 12)).foregroundStyle(Palette.textTertiary)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Text(record.weightText).fontWeight(.semibold)
                        Text("kg ×").font(.system(size: 12)).foregroundStyle(Palette.textTertiary)
                        Text(String(record.reps)).fontWeight(.semibold)
                    }
                    .font(.system(size: 14))
                    .monospacedDigit()
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 10)
            }
            if report.hiddenRecords > 0 {
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.2)) { allRecords.toggle() }
                } label: {
                    Text(allRecords ? "Ver menos" : "Ver \(report.hiddenRecords) más")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func muscles(_ report: GymMonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Hairline()
            CaptionLabel(text: "Músculos más trabajados").padding(.horizontal, 4).padding(.top, 14)
            FlatList(report.topMuscles) { item in
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(item.label).font(.system(size: 14, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 8)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.summary)
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if let delta = item.delta(scale: report.deltaScale(today: model.today)) { ReportDeltaText(value: delta) }
                        }
                        .monospacedDigit()
                    }
                    Capsule()
                        .fill(Palette.bg3)
                        .frame(height: 6)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(GymStyle.chart)
                                    .frame(width: geo.size.width * report.barFraction(item))
                            }
                        }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 10)
            }
        }
    }
}

private struct ReportDeltaText: View {
    let value: Int

    var body: some View {
        Text(ReportDelta.label(value))
            .font(.system(size: 10))
            .foregroundStyle(value > 0 ? Palette.sage : Palette.rose)
    }
}

private struct ReportStatLine: View {
    let stats: [ReportStat]

    var body: some View {
        GymFlow {
            ForEach(stats) { stat in
                HStack(spacing: 5) {
                    Text(stat.value).fontWeight(.semibold).foregroundStyle(Palette.textPrimary)
                    if let suffix = stat.suffix { Text(suffix) }
                    if let delta = stat.delta { ReportDeltaText(value: delta) }
                }
            }
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ReportSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 20) {
                ForEach(0..<3, id: \.self) { _ in block(width: 84, height: 18) }
            }
            VStack(spacing: 14) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack {
                        block(width: 130, height: 16)
                        Spacer()
                        block(width: 80, height: 16)
                    }
                }
            }
            VStack(spacing: 14) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(spacing: 6) {
                        HStack {
                            block(width: 90, height: 16)
                            Spacer()
                            block(width: 120, height: 16)
                        }
                        block(width: nil, height: 6)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func block(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(Palette.soft)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .modifier(ShimmerModifier())
            .clipShape(RoundedRectangle(cornerRadius: height / 2, style: .continuous))
    }
}

struct GymReportButton: View {
    let repository: GymRepository
    @State private var open = false

    var body: some View {
        Button {
            Haptics.tap()
            open = true
        } label: {
            Image(systemName: "chart.bar")
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(open ? Palette.accent : Palette.textSecondary)
                .frame(width: 40, height: 40)
                .glassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Reporte mensual")
        .sheet(isPresented: $open) {
            GymReportSheet(repository: repository)
        }
    }
}
#endif
