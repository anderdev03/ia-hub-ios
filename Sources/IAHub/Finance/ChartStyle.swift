#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import Charts

extension View {
    @ViewBuilder
    func subtleChartGrid(showY: Bool = true, reveal: RevealOnAppear.Axis = .horizontal) -> some View {
        if showY {
            self
                .chartXAxis { subtleMarks }
                .chartYAxis { subtleMarks }
                .revealOnAppear(reveal)
        } else {
            self
                .chartXAxis { subtleMarks }
                .chartYAxis(.hidden)
                .revealOnAppear(reveal)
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
