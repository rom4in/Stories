import Foundation
import SwiftData

@Model
final class ViewedStoryRecord {
    @Attribute(.unique) var storyID: String
    var viewedAt: Date

    init(storyID: String, viewedAt: Date = .now) {
        self.storyID = storyID
        self.viewedAt = viewedAt
    }
}
