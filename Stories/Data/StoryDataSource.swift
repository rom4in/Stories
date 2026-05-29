import Foundation

enum StoryDataSource {
    nonisolated static func loadUsers() async throws -> [User] {
        try await Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "stories", withExtension: "json") else {
                throw StoryDataSourceError.missingFile
            }

            let data = try Data(contentsOf: url)
            return try Self.decodeUsers(from: data)
        }.value
    }

    nonisolated static func decodeUsers(from data: Data) throws -> [User] {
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
