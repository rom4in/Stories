import Foundation

/// A source of users and their stories.
///
/// `nonisolated` so implementations can fetch and decode off the main actor.
nonisolated protocol StoryRepository: Sendable {
    func loadUsers() async throws -> [User]
}
