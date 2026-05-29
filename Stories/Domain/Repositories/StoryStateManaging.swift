import Foundation

@MainActor
protocol StoryViewingStateManaging {
    func hasUnviewedStory(for user: User, viewedStoryIDs: Set<String>) -> Bool
    func markViewed(_ story: Story)
}

@MainActor
protocol StoryLikeStateManaging {
    func setLiked(_ story: Story, liked: Bool)
}
