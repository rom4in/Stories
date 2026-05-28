import Foundation
import SwiftData

@Model
final class LikedStoryRecord {
    @Attribute(.unique) var storyID: String
    var likedAt: Date

    init(storyID: String, likedAt: Date = .now) {
        self.storyID = storyID
        self.likedAt = likedAt
    }
}
