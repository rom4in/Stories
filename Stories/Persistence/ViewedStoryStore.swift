import Foundation
import SwiftData

enum ViewedStoryStore {
    static func hasUnviewedStory(for user: User, viewedStoryIDs: Set<String>) -> Bool {
        user.stories.contains { !viewedStoryIDs.contains($0.id) }
    }

    @MainActor
    static func markViewed(_ story: Story, in modelContext: ModelContext) {
        let storyID = story.id
        let descriptor = FetchDescriptor<ViewedStoryRecord>(
            predicate: #Predicate { record in
                record.storyID == storyID
            }
        )

        do {
            if let record = try modelContext.fetch(descriptor).first {
                record.viewedAt = .now
            } else {
                modelContext.insert(ViewedStoryRecord(storyID: story.id))
            }

            try modelContext.save()
        } catch {
            assertionFailure("Failed to persist viewed story state: \(error)")
        }
    }
}
