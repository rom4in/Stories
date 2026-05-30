import SwiftData
import Testing
@testable import Stories

/// Exercises the real SwiftData-backed store against an in-memory container, so persistence
/// (the thing the brief emphasises) is actually verified — a second store reading the same
/// container stands in for relaunching the app.
@MainActor
struct StoryStateStoreTests {

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: ViewedStoryRecord.self, LikedStoryRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    @Test func viewedStateSurvivesReload() throws {
        let container = try makeContainer()
        let store = StoryStateStore(modelContainer: container)

        store.markViewed(Fixture.story("story-1"))

        let reloaded = StoryStateStore(modelContainer: container)
        #expect(reloaded.viewedStoryIDs.contains("story-1"))
    }

    @Test func likeThenUnlikeSurvivesReload() throws {
        let container = try makeContainer()
        let store = StoryStateStore(modelContainer: container)
        let story = Fixture.story("story-1")

        store.setLiked(story, liked: true)
        #expect(StoryStateStore(modelContainer: container).likedStoryIDs.contains("story-1"))

        store.setLiked(story, liked: false)
        #expect(StoryStateStore(modelContainer: container).likedStoryIDs.contains("story-1") == false)
    }

    @Test func markingViewedIsIdempotent() throws {
        let container = try makeContainer()
        let store = StoryStateStore(modelContainer: container)
        let story = Fixture.story("story-1")

        store.markViewed(story)
        store.markViewed(story)

        let records = try container.mainContext.fetch(FetchDescriptor<ViewedStoryRecord>())
        #expect(records.count == 1)
        #expect(store.viewedStoryIDs == ["story-1"])
    }

    @Test func hasUnviewedStoryReflectsViewedSet() throws {
        let container = try makeContainer()
        let store = StoryStateStore(modelContainer: container)
        let user = Fixture.user("user-1", storyCount: 2)

        #expect(store.hasUnviewedStory(for: user))

        for story in user.stories {
            store.markViewed(story)
        }

        #expect(store.hasUnviewedStory(for: user) == false)
    }
}
