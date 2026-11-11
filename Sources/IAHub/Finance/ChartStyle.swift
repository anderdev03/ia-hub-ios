#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts

extension View {
    @ViewBuilder
    func subtleChartGrid(showY: Bool = true) -> some View {
        if showY {
            self
                .chartXAxis { subtleMarks }
                .chartYAxis { subtleMarks }
        } else {
            self
                .chartXAxis { subtleMarks }
                .chartYAxis(.hidden)
        }
    }

    private var subtleMarks: some AxisContent {
        AxisMarks { _ in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                .foregroundStyle(Palette.divider.opacity(0.22))
            AxisValueLabel()
                .foregroundStyle(Palette.textTertiary)
        }
    }
}
#endif
