import Foundation
import SwiftData

enum LikedStoryStore {
    @MainActor
    static func setLiked(_ story: Story, liked: Bool, in modelContext: ModelContext) {
        let storyID = story.id
        let descriptor = FetchDescriptor<LikedStoryRecord>(
            predicate: #Predicate { record in
                record.storyID == storyID
            }
        )

        do {
            if liked {
                if let record = try modelContext.fetch(descriptor).first {
                    record.likedAt = .now
                } else {
                    modelContext.insert(LikedStoryRecord(storyID: story.id))
                }
            } else if let record = try modelContext.fetch(descriptor).first {
                modelContext.delete(record)
            }

            try modelContext.save()
        } catch {
            assertionFailure("Failed to persist liked story state: \(error)")
        }
    }
}
