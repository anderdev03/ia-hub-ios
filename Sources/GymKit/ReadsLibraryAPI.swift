import Foundation

public struct ReadsLibraryData: Decodable, Equatable, Sendable {
    public let name: String?
    public let books: [String]?
    public let title: String?
    public let author: String?
}

public struct ReadsLibraryItem: Decodable, Equatable, Sendable {
    public let kind: String
    public let key: String
    public let data: ReadsLibraryData?
    public let editedAt: String
    public let updatedAt: String
}

public struct ReadsLibraryPage: Decodable, Equatable, Sendable {
    public let items: [ReadsLibraryItem]
    public let serverTime: String?
}

public struct ReadsLibraryPut: Decodable, Equatable, Sendable {
    public let applied: Bool
    public let item: ReadsLibraryItem
}

public struct ReadsCoverEntry: Decodable, Equatable, Sendable {
    public let document: String
    public let updatedAt: String
}

public struct ReadsCoverList: Decodable, Equatable, Sendable {
    public let items: [ReadsCoverEntry]
}

public struct ReadsCoverFile: Decodable, Equatable, Sendable {
    public let document: String
    public let data: String
    public let updatedAt: String
}
