#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import ReadsKit

@MainActor
final class ReadsSessions: ObservableObject {
    @Published private(set) var sessions: [ReadingSession]
    @Published private(set) var all: [ReadingSession]
    private var remote: [ReadingSession]
    private var serverDocuments: Set<String>?
    private var localBookIDs: Set<String> = []
    private let url = ReadsPaths.support.appendingPathComponent("sessions.json")
    private let remoteURL = ReadsPaths.support.appendingPathComponent("sessions-server.json")
    private var clock: SessionClock?
    private var current: (bookID: String, document: String)?
    private var uploading = false
    private var lastRemoteFetch = Date.distantPast

    init() {
        ReadsPaths.ensureFolders()
        let loaded = SessionStorage.load(from: url)
        let cached = SessionStorage.load(from: remoteURL)
        sessions = loaded
        remote = cached
        all = SessionLog.combine(local: loaded, remote: cached)
        localBookIDs = []
    }

    private func rebuild() {
        all = SessionLog.visible(SessionLog.combine(local: sessions, remote: remote), serverDocuments: serverDocuments, localBookIDs: localBookIDs)
    }

    func refreshRemote(sync: ReadsSync, localBookIDs ids: Set<String>, force: Bool = false) async {
        if localBookIDs != ids {
            localBookIDs = ids
            rebuild()
        }
        if !force, Date().timeIntervalSince(lastRemoteFetch) < 300 { return }
        guard sync.isConfigured, let client = sync.client(), let fetched = try? await client.fetchSessionLog() else { return }
        if let progress = try? await client.listDocuments(limit: 500), let library = try? await client.listLibrary() {
            serverDocuments = Set((progress + library).map { $0.document.lowercased() })
        }
        lastRemoteFetch = Date()
        remote = fetched
        SessionStorage.save(fetched, to: remoteURL)
        rebuild()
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
            rebuild()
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
        rebuild()
    }
}
#endif
