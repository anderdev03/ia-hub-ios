import Foundation

public enum ExerciseImage {
    public static func isGif(_ url: String) -> Bool {
        url.lowercased().hasSuffix(".gif")
    }

    public static func thumb(_ url: String) -> String {
        guard isGif(url) else { return url }
        return String(url.dropLast(4)) + ".thumb.webp"
    }
}

public enum MuscleMap {
    static let labelToRegion: [String: String] = [
        "abdominales": "abs", "abductores": "abductors", "aductores": "adductors",
        "bíceps": "biceps", "biceps": "biceps", "gemelos": "calves", "pecho": "chest",
        "antebrazos": "forearms", "antebrazo": "forearms", "glúteos": "glutes",
        "isquiotibiales": "hamstrings", "dorsales": "lats", "lumbar": "lowerback",
        "espalda media": "midback", "cuello": "neck", "cuádriceps": "quads",
        "hombros": "shoulders", "trapecios": "traps", "tríceps": "triceps",
    ]

    static let categoryRegions: [String: [String]] = [
        "pecho": ["chest"], "espalda": ["lats", "midback", "traps"], "hombros": ["shoulders"],
        "bíceps": ["biceps"], "tríceps": ["triceps"], "piernas": ["quads", "hamstrings", "glutes"],
        "antebrazo": ["forearms"], "core": ["abs"],
    ]

    public static func regions(muscles: [String], category: String?) -> [String] {
        var seen = Set<String>()
        let fromMuscles = muscles.compactMap { labelToRegion[$0.trimmingCharacters(in: .whitespaces).lowercased()] }
            .filter { seen.insert($0).inserted }
        if !fromMuscles.isEmpty { return fromMuscles }
        return categoryRegions[(category ?? "").lowercased()] ?? []
    }
}
