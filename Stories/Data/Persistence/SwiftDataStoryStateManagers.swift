import Foundation
import SwiftData

@MainActor
struct SwiftDataStoryViewingStateManager: StoryViewingStateManaging {
    let modelContext: ModelContext

    func hasUnviewedStory(for user: User, viewedStoryIDs: Set<String>) -> Bool {
        ViewedStoryStore.hasUnviewedStory(for: user, viewedStoryIDs: viewedStoryIDs)
    }

    func markViewed(_ story: Story) {
        ViewedStoryStore.markViewed(story, in: modelContext)
    }
}

@MainActor
struct SwiftDataStoryLikeStateManager: StoryLikeStateManaging {
    let modelContext: ModelContext

    func setLiked(_ story: Story, liked: Bool) {
        LikedStoryStore.setLiked(story, liked: liked, in: modelContext)
    }
}
