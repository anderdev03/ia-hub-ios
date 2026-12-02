import XCTest
import Foundation
@testable import ReadsKit

final class DocumentHashTests: XCTestCase {
    func testMD5Vectors() {
        XCTAssertEqual(MD5.hex(""), "d41d8cd98f00b204e9800998ecf8427e")
        XCTAssertEqual(MD5.hex("abc"), "900150983cd24fb0d6963f7d28e17f72")
        XCTAssertEqual(MD5.hex("message digest"), "f96b697d7cb7938d525a2f31aaf161d0")
        XCTAssertEqual(MD5.hex(String(repeating: "1234567890", count: 8)), "57edf4a22be3c955ac49da2e2107b67a")
    }

    func testMD5Incremental() {
        var md5 = MD5()
        md5.update(Data("mess".utf8))
        md5.update(Data("age digest".utf8))
        XCTAssertEqual(md5.finalizeHex(), "f96b697d7cb7938d525a2f31aaf161d0")
    }

    func testOffsets() {
        XCTAssertEqual(DocumentHash.offsets(), [0, 1024, 4096, 16384, 65536, 262144, 1048576, 4194304, 16777216, 67108864, 268435456, 1073741824])
    }

    func testPartialMD5MatchesManualSampling() throws {
        let size = 70_000
        let bytes = (0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reads-\(UUID().uuidString).epub")
        try Data(bytes).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var expected = MD5()
        for offset in [0, 1024, 4096, 16384, 65536] {
            expected.update(Data(bytes[offset..<min(offset + 1024, size)]))
        }
        XCTAssertEqual(DocumentHash.partialMD5(of: url), expected.finalizeHex())
    }

    func testSmallFileOnlyFirstSample() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reads-\(UUID().uuidString).epub")
        try Data("hola".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(DocumentHash.partialMD5(of: url), MD5.hex("hola"))
    }

    func testFilenameAndAuthKey() {
        let url = URL(fileURLWithPath: "/a/b/El héroe de las eras.epub")
        XCTAssertEqual(DocumentHash.filenameMD5(of: url), MD5.hex("El héroe de las eras.epub"))
        XCTAssertEqual(DocumentHash.authKey(password: "abc"), "900150983cd24fb0d6963f7d28e17f72")
    }
}
