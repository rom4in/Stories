import Foundation

struct LoadStoriesUseCase {
    var execute: () async throws -> [User]
}

extension LoadStoriesUseCase {
    nonisolated static let live = LoadStoriesUseCase(
        execute: {
            try await BundleStoryRepository().loadUsers()
        }
    )
}
