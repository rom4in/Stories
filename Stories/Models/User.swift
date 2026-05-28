import Foundation

struct User: Codable, Hashable, Identifiable {
    let id: String
    let username: String
    let displayName: String
    let avatarImageURL: URL
    let stories: [Story]
}
