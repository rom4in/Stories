import Foundation

protocol StoryRepository {
    func loadUsers() async throws -> [User]
}
