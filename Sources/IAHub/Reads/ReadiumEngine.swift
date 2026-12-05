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

    private static func frontCover(of publication: Publication) async -> UIImage? {
        guard let link = publication.readingOrder.first,
              let resource = publication.get(link),
              case .success(let data) = await resource.read(range: nil) else { return nil }
        return await Task.detached(priority: .utility) { () -> UIImage? in
            guard let full = UIImage(data: data), let cg = full.cgImage,
                  Double(cg.width) > Double(cg.height) * 1.4 else { return nil }
            let half = cg.width / 2
            guard let cropped = cg.cropping(to: CGRect(x: half, y: 0, width: cg.width - half, height: cg.height)) else { return nil }
            let source = UIImage(cgImage: cropped)
            let scale = min(720 / CGFloat(cropped.height), 480 / CGFloat(cropped.width), 1)
            let size = CGSize(width: CGFloat(cropped.width) * scale, height: CGFloat(cropped.height) * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                source.draw(in: CGRect(origin: .zero, size: size))
            }
        }.value
    }

    static func metadata(of file: URL) async -> BookMetadata? {
        guard let opened = try? await open(file) else { return nil }
        let publication = opened.publication
        let authors = publication.metadata.authors.map { $0.name }.joined(separator: ", ")
        var image: UIImage?
        if case .success(let value) = await publication.coverFitting(maxSize: CGSize(width: 480, height: 720)) {
            image = value
        }
        if file.pathExtension.lowercased() == "cbz", let front = await frontCover(of: publication) { image = front }
        return BookMetadata(title: publication.metadata.title, author: authors, cover: image, rtl: publication.metadata.readingProgression == .rtl)
    }
}
#endif
