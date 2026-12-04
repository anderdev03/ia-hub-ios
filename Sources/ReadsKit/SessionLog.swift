import Foundation

public enum SessionLog {
    public static func parse(_ data: Data) -> [ReadingSession] {
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        var result = [ReadingSession]()
        for line in text.split(whereSeparator: \.isNewline) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let document = object["doc"] as? String, document.count == 32,
                  let start = integer(object["start"]), let seconds = integer(object["secs"]),
                  start > 0, seconds > 0 else { continue }
            result.append(ReadingSession(
                id: "srv-\(document)-\(start)-\(seconds)",
                bookID: document.lowercased(),
                document: document.lowercased(),
                startedAt: Date(timeIntervalSince1970: TimeInterval(start)),
                endedAt: Date(timeIntervalSince1970: TimeInterval(start + seconds)),
                seconds: seconds,
                utcOffsetMinutes: integer(object["tz"]) ?? 0,
                uploaded: true
            ))
        }
        return result
    }

    public static func combine(local: [ReadingSession], remote: [ReadingSession]) -> [ReadingSession] {
        var known = Set<String>()
        for session in local {
            known.insert("\(session.document.lowercased())|\(Int(session.startedAt.timeIntervalSince1970))")
        }
        var seen = Set<String>()
        var extra = [ReadingSession]()
        for session in remote {
            let key = "\(session.document.lowercased())|\(Int(session.startedAt.timeIntervalSince1970))"
            guard !known.contains(key), seen.insert(key).inserted else { continue }
            extra.append(session)
        }
        return (local + extra).sorted { $0.startedAt < $1.startedAt }
    }

    /// Oculta las sesiones de libros que ya no existen en el servidor ni en este dispositivo
    /// (el servidor no permite borrar sesiones sueltas, solo el documento).
    public static func visible(_ sessions: [ReadingSession], serverDocuments: Set<String>?, localBookIDs: Set<String>) -> [ReadingSession] {
        guard let serverDocuments else { return sessions }
        return sessions.filter {
            serverDocuments.contains($0.document.lowercased()) || localBookIDs.contains($0.bookID) || localBookIDs.contains($0.document)
        }
    }

    private static func integer(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? Double { return Int(value) }
        return nil
    }
}
