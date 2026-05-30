import Foundation
import SwiftData

@MainActor
extension StoryStateUseCases {
    static func swiftData(modelContext: ModelContext) -> StoryStateUseCases {
        let viewingStateManager = SwiftDataStoryViewingStateManager(modelContext: modelContext)
        let likeStateManager = SwiftDataStoryLikeStateManager(modelContext: modelContext)

        return StoryStateUseCases(
            hasUnviewedStory: viewingStateManager.hasUnviewedStory,
            markViewed: viewingStateManager.markViewed,
            setLiked: likeStateManager.setLiked
        )
    }
}
