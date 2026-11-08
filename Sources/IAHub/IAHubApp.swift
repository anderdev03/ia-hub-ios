#if canImport(SwiftUI)
import SwiftUI

@main
struct IAHubApp: App {
    var body: some Scene {
        WindowGroup {
            TerminalView()
                .preferredColorScheme(.dark)
        }
    }
}
#endif
