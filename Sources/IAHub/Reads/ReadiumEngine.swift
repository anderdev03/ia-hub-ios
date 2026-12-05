#if canImport(UIKit)
import Foundation
import UIKit
import ReadiumShared
import ReadiumStreamer

struct BookMetadata {
    let title: String?
    let author: String
    let cover: UIImage?
    let rtl: Bool
}

final class OpenedBook {
    let publication: Publication

    init(publication: Publication) {
        self.publication = publication
    }

    var title: String { publication.metadata.title ?? "" }
}

enum ReadiumEngineError: Error {
    case unreadable
}

enum ReadiumEngine {
    private static let httpClient = DefaultHTTPClient()
    private static let assetRetriever = AssetRetriever(httpClient: httpClient)
    private static let opener = PublicationOpener(
        parser: DefaultPublicationParser(
            httpClient: httpClient,
            assetRetriever: assetRetriever,
            pdfFactory: DefaultPDFDocumentFactory()
        )
    )

    static func open(_ file: URL) async throws -> OpenedBook {
        guard let fileURL = FileURL(url: file) else { throw ReadiumEngineError.unreadable }
        let asset = try await assetRetriever.retrieve(url: fileURL).get()
        let publication = try await opener.open(asset: asset, allowUserInteraction: false).get()
        guard !publication.isRestricted else { throw ReadiumEngineError.unreadable }
        return OpenedBook(publication: publication)
    }

    static func metadata(of file: URL) async -> BookMetadata? {
        guard let opened = try? await open(file) else { return nil }
        let publication = opened.publication
        let authors = publication.metadata.authors.map { $0.name }.joined(separator: ", ")
        var image: UIImage?
        if case .success(let value) = await publication.coverFitting(maxSize: CGSize(width: 480, height: 720)) {
            image = value
        }
        return BookMetadata(title: publication.metadata.title, author: authors, cover: image, rtl: publication.metadata.readingProgression == .rtl)
    }
}
#endif
