import Foundation

enum StoryDataSource {
    static func loadUsers() throws -> [User] {
        guard let url = Bundle.main.url(forResource: "stories", withExtension: "json") else {
            throw StoryDataSourceError.missingFile
        }

        let data = try Data(contentsOf: url)
        return try decodeUsers(from: data)
    }

    static func decodeUsers(from data: Data) throws -> [User] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([User].self, from: data)
    }
}

enum StoryDataSourceError: LocalizedError {
    case missingFile

    var errorDescription: String? {
        switch self {
        case .missingFile:
            "Could not find stories.json in the app bundle."
        }
    }
}
