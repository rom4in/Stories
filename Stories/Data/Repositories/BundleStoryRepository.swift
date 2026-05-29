import Foundation

struct BundleStoryRepository: StoryRepository {
    func loadUsers() async throws -> [User] {
        try await StoryDataSource.loadUsers()
    }
}
