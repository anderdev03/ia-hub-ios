import Foundation

public enum DocumentMatching: String, Sendable, CaseIterable {
    case binary
    case filename
}

public enum DocumentHash {
    public static let step = 1024
    public static let sampleSize = 1024

    public static func offsets() -> [Int] {
        [0] + (0...10).map { step << (2 * $0) }
    }

    public static func partialMD5(of file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        var md5 = MD5()
        for offset in offsets() {
            guard (try? handle.seek(toOffset: UInt64(offset))) != nil,
                  let sample = try? handle.read(upToCount: sampleSize),
                  !sample.isEmpty else { break }
            md5.update(sample)
        }
        return md5.finalizeHex()
    }

    public static func filenameMD5(of file: URL) -> String {
        MD5.hex(file.lastPathComponent)
    }

    public static func identifier(of file: URL, matching: DocumentMatching) -> String? {
        switch matching {
        case .binary: return partialMD5(of: file)
        case .filename: return filenameMD5(of: file)
        }
    }

    public static func authKey(password: String) -> String {
        MD5.hex(password)
    }
}
