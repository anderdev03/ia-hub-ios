#if canImport(SwiftUI)
import SwiftUI

struct TypedText: View {
    let text: String
    let duration: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count = 0

    var body: some View {
        Text(String(text.prefix(count)))
            .foregroundColor(Theme.fg)
            .task(id: text) {
                let total = text.count
                guard total > 0 else { return }
                if reduceMotion {
                    count = total
                    return
                }
                count = 0
                let step = UInt64(duration / Double(total) * 1_000_000_000)
                for i in 1...total {
                    try? await Task.sleep(nanoseconds: step)
                    if Task.isCancelled { return }
                    count = i
                }
            }
    }
}

struct BlinkingCursor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.55)) { context in
            let on = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0
            Rectangle()
                .fill(Theme.tan)
                .frame(width: 9, height: 19)
                .opacity(on ? 1 : 0)
                .padding(.leading, 2)
                .accessibilityHidden(true)
        }
    }
}
#endif
