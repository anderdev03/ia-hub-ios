#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import FinanceKit
import GymKit

struct ProgressTarget: Identifiable {
    let section: ProgressSection
    let row: ProgressRow

    var id: String { section.rawValue + ":" + row.id }
}

struct ProgressDetailSheet: View {
    let repository: GymRepository
    let target: ProgressTarget
    let range: GymRange
    let today: Day

    @State private var detail: ProgressDetail?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 4) {
                    Text(target.row.title).pageTitleStyle(size: 26).multilineTextAlignment(.center)
                    Text(target.row.subtitle).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                .frame(maxWidth: .infinity)
                if let detail {
                    content(detail)
                } else if failed {
                    Text("Todavía no hay datos para mostrar.").font(.subheadline).foregroundStyle(Palette.textSecondary)
                } else {
                    SkeletonCard(height: 240)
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
            if let value = try? await repository.progressDetail(section: target.section, id: target.row.id, range: range, today: today) {
                withAnimation(.easeInOut(duration: 0.3)) { detail = value }
            } else {
                failed = true
            }
        }
    }

    private func content(_ detail: ProgressDetail) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 0) {
                stat("Último", detail.last.map { value($0.value, detail) } ?? "—")
                stat("Mejor", detail.best.map { value($0.value, detail) } ?? "—")
                stat("Cambio", detail.changePercent.map { "\($0 >= 0 ? "+" : "")\($0)%" } ?? "—", tint: tint(detail.trend))
            }
            VStack(alignment: .leading, spacing: 10) {
                CaptionLabel(text: detail.metric)
                chart(detail)
            }
            VStack(alignment: .leading, spacing: 4) {
                CaptionLabel(text: "Sesiones")
                VStack(spacing: 0) {
                    let rows = Array(detail.points.reversed())
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, point in
                        HStack {
                            Text(dayText(point.day)).font(.system(size: 14)).foregroundStyle(Palette.textSecondary)
                            Spacer()
                            Text(value(point.value, detail)).font(.system(size: 14, weight: .medium)).monospacedDigit()
                        }
                        .padding(.vertical, 11)
                        if index < rows.count - 1 { Hairline() }
                    }
                }
            }
        }
    }

    private func chart(_ detail: ProgressDetail) -> some View {
        Chart {
            ForEach(detail.points) { point in
                LineMark(x: .value("Día", point.day), y: .value("Valor", point.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Palette.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                AreaMark(x: .value("Día", point.day), y: .value("Valor", point.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Palette.accent.opacity(0.12))
                PointMark(x: .value("Día", point.day), y: .value("Valor", point.value))
                    .foregroundStyle(point.id == detail.best?.id ? GymStyle.record : Palette.accent)
                    .symbolSize(point.id == detail.best?.id ? 70 : 28)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.divider.opacity(0.22))
                AxisValueLabel().foregroundStyle(Palette.textTertiary)
            }
        }
        .frame(height: 200)
        .revealOnAppear(.horizontal)
    }

    private func stat(_ label: String, _ text: String, tint: Color = Palette.textPrimary) -> some View {
        VStack(spacing: 4) {
            CaptionLabel(text: label)
            Text(text).font(.system(size: 17, weight: .semibold)).monospacedDigit().foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func tint(_ trend: TrendDirection?) -> Color {
        switch trend {
        case .up: return GymStyle.done
        case .down: return Palette.rose
        default: return Palette.textPrimary
        }
    }

    private func value(_ number: Double, _ detail: ProgressDetail) -> String {
        let text = number > 999 ? GymText.thousands(Int(number.rounded())) : GymText.kg((number * 10).rounded() / 10)
        return "\(text) \(detail.unit)"
    }

    private func dayText(_ key: String) -> String {
        guard let day = Day(key: key) else { return key }
        return "\(day.day) \(Day.shortMonthNames[day.month - 1]) \(day.year)"
    }
}
#endif
