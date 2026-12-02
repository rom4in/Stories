import Foundation

nonisolated struct BundleStoryRepository: StoryRepository {
    func loadUsers() async throws -> [User] {
        try await StoryDataSource.loadUsers()
    }
}
