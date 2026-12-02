import Foundation

struct LoadStoriesUseCase {
    var execute: () async throws -> [User]
}

extension LoadStoriesUseCase {
    /// Loads from `repository`, passing its users and errors straight through.
    nonisolated init(repository: some StoryRepository) {
        self.init(execute: { try await repository.loadUsers() })
    }

    /// Fetches the stories from the server. There is no bundled or cached fallback: a failed
    /// load surfaces as a `StoryLoadError`.
    nonisolated static let live = LoadStoriesUseCase(repository: RemoteStoryRepository())

    /// In-code users for `#Preview`s, so previews never hit the network.
    nonisolated static let preview = LoadStoriesUseCase(execute: { User.previews })
}
