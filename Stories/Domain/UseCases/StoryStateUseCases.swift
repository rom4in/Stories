import Foundation

struct StoryStateUseCases {
    var hasUnviewedStory: (_ user: User, _ viewedStoryIDs: Set<String>) -> Bool
    var markViewed: (_ story: Story) -> Void
    var setLiked: (_ story: Story, _ liked: Bool) -> Void
}

extension StoryStateUseCases {
    nonisolated static let noop = StoryStateUseCases(
        hasUnviewedStory: { user, viewedStoryIDs in
            user.stories.contains { !viewedStoryIDs.contains($0.id) }
        },
        markViewed: { _ in },
        setLiked: { _, _ in }
    )
}
