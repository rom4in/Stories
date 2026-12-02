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

    @Test func persistentStoreWritesThroughToItsContainer() throws {
        let container = try makeContainer()
        let store = StoryStateStore.persistent { container }

        store.markViewed(Fixture.story("story-1"))

        #expect(StoryStateStore(modelContainer: container).viewedStoryIDs.contains("story-1"))
    }

    /// The on-disk store failing to open used to crash the app at launch (`try!`).
    @Test func persistentStoreFallsBackToMemoryWhenTheContainerFails() {
        let store = StoryStateStore.persistent { throw TestError.load }

        #expect(store.viewedStoryIDs.isEmpty)
        store.markViewed(Fixture.story("story-1"))
        store.setLiked(Fixture.story("story-1"), liked: true)

        #expect(store.viewedStoryIDs.contains("story-1"))
        #expect(store.isLiked(Fixture.story("story-1")))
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

    // MARK: Observation — what keeps the home rail live

    @Test func markingViewedNotifiesRailObservers() {
        let store = StoryStateStore.inMemory()
        let user = Fixture.user("user-1", storyCount: 2)

        // The rail reads seen state through `hasUnviewedStory(for:)`.
        let fired = observationFires(tracking: { store.hasUnviewedStory(for: user) }) {
            store.markViewed(user.stories[0])
        }

        #expect(fired)
    }

    @Test func remarkingASeenStoryDoesNotNotify() {
        let store = StoryStateStore.inMemory()
        let story = Fixture.story("story-1")
        store.markViewed(story)

        let fired = observationFires(tracking: { store.viewedStoryIDs }) {
            store.markViewed(story)
        }

        #expect(fired == false)
    }

    @Test func likingNotifiesLikeObserversOnly() {
        let store = StoryStateStore.inMemory()
        let story = Fixture.story("story-1")

        let likedFired = observationFires(tracking: { store.likedStoryIDs }) {
            store.setLiked(story, liked: true)
        }
        let viewedFired = observationFires(tracking: { store.viewedStoryIDs }) {
            store.setLiked(story, liked: false)
        }

        #expect(likedFired)
        #expect(viewedFired == false)
    }

    @Test func redundantLikeWritesDoNotNotify() {
        let store = StoryStateStore.inMemory()
        let story = Fixture.story("story-1")
        store.setLiked(story, liked: true)

        let relikeFired = observationFires(tracking: { store.likedStoryIDs }) {
            store.setLiked(story, liked: true)
        }
        store.setLiked(story, liked: false)
        let reunlikeFired = observationFires(tracking: { store.likedStoryIDs }) {
            store.setLiked(story, liked: false)
        }

        #expect(relikeFired == false)
        #expect(reunlikeFired == false)
        #expect(store.likedStoryIDs.isEmpty)
    }
}
