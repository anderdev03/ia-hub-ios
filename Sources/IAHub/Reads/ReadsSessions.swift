#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import ReadsKit

@MainActor
final class ReadsSessions: ObservableObject {
    @Published private(set) var sessions: [ReadingSession]
    private let url = ReadsPaths.support.appendingPathComponent("sessions.json")
    private var clock: SessionClock?
    private var current: (bookID: String, document: String)?
    private var uploading = false

    init() {
        ReadsPaths.ensureFolders()
        sessions = SessionStorage.load(from: url)
    }

    func begin(bookID: String, document: String) {
        guard clock == nil else { return }
        clock = SessionClock(start: Date())
        current = (bookID, document)
    }

    func activity() {
        clock?.activity(at: Date())
    }

    func end() {
        guard let clock, let current else { return }
        self.clock = nil
        self.current = nil
        if let session = clock.finish(bookID: current.bookID, document: current.document, now: Date()) {
            sessions.append(session)
            SessionStorage.save(sessions, to: url)
        }
    }

    func uploadPending(sync: ReadsSync) async {
        guard sync.isConfigured, !uploading, let client = sync.client() else { return }
        let pending = sessions.filter { !$0.uploaded && $0.document.count == 32 }
        guard !pending.isEmpty else { return }
        uploading = true
        defer { uploading = false }
        guard let accepted = try? await client.pushSessions(deviceID: sync.deviceID, sessions: pending), !accepted.isEmpty else { return }
        for index in sessions.indices where accepted.contains(sessions[index].id) {
            sessions[index].uploaded = true
        }
        SessionStorage.save(sessions, to: url)
    }
}
#endif
