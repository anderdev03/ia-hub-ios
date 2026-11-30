#if canImport(SwiftUI)
import SwiftUI

@main
struct IAHubApp: App {
    @StateObject private var hub = GymAuthSession()

    var body: some Scene {
        WindowGroup {
            TerminalView(hub: hub)
                .preferredColorScheme(.dark)
                .task { await hub.restore() }
        }
    }
}
#endif
