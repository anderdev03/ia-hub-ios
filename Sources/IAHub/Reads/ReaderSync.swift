#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import ReadsKit

@MainActor
final class ReaderSyncCoordinator {
    enum Outcome {
        case pushed(String)
        case throttled
        case remoteAhead
        case same
        case failed(String)
        case unavailable
    }

    private let book: Book
    private let file: URL
    private let sync: ReadsSync
    private let handle: ReaderHandle
    private(set) var ready = false
    private var running = false

    init(book: Book, file: URL, sync: ReadsSync, handle: ReaderHandle) {
        self.book = book
        self.file = file
        self.sync = sync
        self.handle = handle
    }

    func markReady() {
        ready = true
    }

    func pushCurrent(force: Bool, override: Bool = false) async -> Outcome {
        guard sync.isConfigured, let reader = handle.reader else { return .unavailable }
        if !force, let progress = reader.currentProgress, !sync.shouldPush(progress: progress, force: false) {
            return .throttled
        }
        guard let payload = await reader.currentPushPayload() else { return .unavailable }
        return await push(payload, reader: reader, force: force, override: override)
    }

    func push(_ payload: EPUBReaderController.PushPayload, reader: EPUBReaderController, force: Bool, override: Bool = false) async -> Outcome {
        guard sync.isConfigured, !running else { return .unavailable }
        guard sync.shouldPush(progress: payload.percentage, force: force) else { return .throttled }
        running = true
        defer { running = false }
        if override {
            let sent = await sync.push(book: book, file: file, progress: payload.progress, percentage: payload.percentage)
            return sent ? .pushed(PercentFormat.text(payload.percentage)) : .failed(sync.lastPush ?? "No se pudo enviar el progreso.")
        }
        switch await sync.remoteResult(for: book, file: file) {
        case .failed:
            return .failed(sync.lastCheck ?? "No se pudo consultar el servidor.")
        case .missing:
            break
        case .found(let remote):
            if remote.deviceID != sync.deviceID {
                let placement = await reader.remotePlacement(progress: remote.progress, percentage: remote.percentage)
                switch placement {
                case .ahead?:
                    return .remoteAhead
                case .same?:
                    return .same
                case .behind?:
                    break
                case nil:
                    if SyncDecision.shouldOfferRemote(remote: remote, localProgress: payload.percentage, localDeviceID: sync.deviceID) {
                        return .remoteAhead
                    }
                }
            }
        }
        let sent = await sync.push(book: book, file: file, progress: payload.progress, percentage: payload.percentage)
        if sent { return .pushed(PercentFormat.text(payload.percentage)) }
        return .failed(sync.lastPush ?? "No se pudo enviar el progreso.")
    }
}
#endif
