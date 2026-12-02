import Foundation

/// In-code users for `#Preview`s. The app has no bundled stories, so previews use these
/// instead of loading from the server.
extension User {
    /// One user with a few stories.
    nonisolated static let preview = previews[0]

    /// A small rail's worth of users, each with at least one story.
    nonisolated static let previews: [User] = [
        previewUser("alex", displayName: "Alex", avatarID: 1005, storyIDs: [1011, 1015, 1020]),
        previewUser("sam", displayName: "Sam", avatarID: 1006, storyIDs: [1024, 1027]),
        previewUser("jordan", displayName: "Jordan", avatarID: 1009, storyIDs: [1031]),
        previewUser("riley", displayName: "Riley", avatarID: 1012, storyIDs: [1033, 1035]),
        previewUser("casey", displayName: "Casey", avatarID: 1014, storyIDs: [1036, 1037, 1040]),
        previewUser("morgan", displayName: "Morgan", avatarID: 1016, storyIDs: [1041])
    ]

    /// Builds a user whose images are deterministic `picsum.photos` URLs, like the server's.
    nonisolated private static func previewUser(
        _ username: String,
        displayName: String,
        avatarID: Int,
        storyIDs: [Int]
    ) -> User {
        let referenceDate = Date(timeIntervalSince1970: 1_796_115_600) // 1 Dec 2026, 09:00 UTC, like the server data
        return User(
            id: "preview-\(username)",
            username: username,
            displayName: displayName,
            avatarImageURL: URL(string: "https://picsum.photos/id/\(avatarID)/200/200")!,
            stories: storyIDs.enumerated().map { offset, imageID in
                Story(
                    id: "preview-\(username)-story-\(offset + 1)",
                    imageURL: URL(string: "https://picsum.photos/id/\(imageID)/1080/1920")!,
                    createdAt: referenceDate.addingTimeInterval(Double(offset) * 1_800)
                )
            }
        )
    }
}
