#if canImport(SwiftUI)
import SwiftUI

struct BlinkingCursor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.55)) { context in
            let on = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0
            Rectangle()
                .fill(Theme.tan)
                .frame(width: 9.6, height: 18.4)
                .opacity(on ? 1 : 0)
                .padding(.leading, 2)
                .accessibilityHidden(true)
        }
    }
}
#endif
