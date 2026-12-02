import Foundation
import Observation
import Testing
@testable import Stories

/// The viewer's state machine: where it starts, how the progress timer is gated, how it
/// steps through stories, and how like/seen state is reflected and persisted.
///
/// Seen/liked state is seeded by writing to an in-memory `StoryStateStore` before constructing
/// the view model, mirroring how the real store hands persisted state to the viewer.
///
/// Cross-user transitions run through `withAnimation(_:completion:)`. In a headless test the
/// completion's commit — which user becomes active, whether `isTransitioning` has cleared — is
/// not reliably observable (it may fire synchronously or not at all), so these tests assert
/// only the synchronously guaranteed contract: the dismiss signal, and that the pager retargets
/// toward the neighbouring user.
@MainActor
struct StoryViewModelTests {

    // MARK: Initial position

    @Test func initClampsOutOfRangeUserIndex() {
        let vm = StoryViewModel(users: Fixture.users(3), initialUserIndex: 99)
        #expect(vm.currentUserIndex == 0)
    }

    @Test func initStartsAtFirstUnviewedStory() {
        let store = StoryStateStore.inMemory()
        store.markViewed(Fixture.story("user-1-story-1"))

        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 3), initialUserIndex: 0, store: store)

        #expect(vm.currentStoryIndex == 1)
    }

    @Test func initReflectsPersistedLikeState() {
        let store = StoryStateStore.inMemory()
        store.setLiked(Fixture.story("user-1-story-1"), liked: true)

        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, store: store)

        #expect(vm.isCurrentStoryLiked)
    }

    // MARK: Progress gating

    @Test func progressHoldsUntilImageIsReady() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0)

        #expect(vm.isCurrentStoryReady == false)
        #expect(vm.advanceProgress() == false)
        #expect(vm.progress == 0)

        vm.markStoryImageLoaded(vm.currentStory.id)

        #expect(vm.isCurrentStoryReady)
        #expect(vm.advanceProgress() == false)
        #expect(abs(vm.progress - 0.01) < 1e-9) // step = 0.05 / storyDuration(5.0)
    }

    @Test func failedImageReleasesTheGate() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0)

        vm.markStoryImageFailed(vm.currentStory.id)

        #expect(vm.isCurrentStoryReady) // so the viewer never hangs on an image that will never arrive
        _ = vm.advanceProgress()
        #expect(vm.progress > 0)
    }

    @Test func pausedViewerDoesNotAdvance() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0)
        vm.markStoryImageLoaded(vm.currentStory.id)
        vm.pause()

        #expect(vm.advanceProgress() == false)
        #expect(vm.progress == 0)
    }

    // MARK: Navigation

    @Test func nextStoryWithinUserAdvancesIndex() {
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 3), initialUserIndex: 0)

        let shouldDismiss = vm.showNextStory()

        #expect(shouldDismiss == false)
        #expect(vm.currentStoryIndex == 1)
        #expect(vm.progress == 0)
    }

    @Test func nextStoryAtTheVeryEndSignalsDismiss() {
        // Single user, single story: nowhere left to go.
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 1), initialUserIndex: 0)
        #expect(vm.showNextStory() == true)
    }

    @Test func nextStoryFromLastStoryMovesToNextUserInsteadOfDismissing() {
        let vm = StoryViewModel(users: Fixture.users(2, storiesEach: 1), initialUserIndex: 0)

        let shouldDismiss = vm.showNextStory()

        #expect(shouldDismiss == false) // there is a next user, so the viewer stays open
        #expect(vm.position == 1)       // the pager retargets toward user index 1
    }

    @Test func previousStoryWithinUserDecrements() {
        let store = StoryStateStore.inMemory()
        store.markViewed(Fixture.story("user-1-story-1"))
        store.markViewed(Fixture.story("user-1-story-2"))

        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 3), initialUserIndex: 0, store: store)
        #expect(vm.currentStoryIndex == 2) // started on the first unviewed story

        vm.showPreviousStory()

        #expect(vm.currentStoryIndex == 1)
    }

    @Test func previousStoryAtTheStartStaysPut() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0)

        vm.showPreviousStory()

        #expect(vm.currentStoryIndex == 0)
        #expect(vm.progress == 0)
    }

    // MARK: Cube faces

    @Test func displayStoryIndexUsesFirstUnviewedForNeighbours() {
        let store = StoryStateStore.inMemory()
        store.markViewed(Fixture.story("user-2-story-1")) // neighbour's first unviewed is index 1

        let vm = StoryViewModel(users: Fixture.users(2, storiesEach: 2), initialUserIndex: 0, store: store)

        #expect(vm.displayStoryIndex(forUserAt: 0) == vm.currentStoryIndex)
        #expect(vm.displayStoryIndex(forUserAt: 1) == 1)
    }

    @Test func displayProgressOnlyTracksTheActiveUser() {
        let vm = StoryViewModel(users: Fixture.users(2, storiesEach: 1), initialUserIndex: 0)
        vm.markStoryImageLoaded(vm.currentStory.id)
        _ = vm.advanceProgress()

        #expect(vm.displayProgress(forUserAt: 0) == vm.progress)
        #expect(vm.displayProgress(forUserAt: 1) == 0)
    }

    // MARK: Like + seen, written through to the store

    @Test func toggleLikeFlipsStateAndPersistsBothWays() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, store: store)

        #expect(vm.toggleLike() == true)
        #expect(vm.isCurrentStoryLiked)
        #expect(store.likedStoryIDs.contains("user-1-story-1"))

        #expect(vm.toggleLike() == false)
        #expect(vm.isCurrentStoryLiked == false)
        #expect(store.likedStoryIDs.contains("user-1-story-1") == false)
    }

    @Test func doubleTapLikeOnlyLikesOnce() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, store: store)

        #expect(vm.like() == true)  // first double tap likes
        #expect(vm.like() == false) // a second double tap must not unlike

        #expect(vm.isCurrentStoryLiked)
        #expect(store.likedStoryIDs.contains("user-1-story-1"))
    }

    @Test func markingViewedUpdatesStateAndPersists() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, store: store)

        vm.markCurrentStoryViewed()

        #expect(vm.viewedStoryIDs.contains("user-1-story-1"))
        #expect(store.viewedStoryIDs.contains("user-1-story-1"))
    }

    // MARK: Seen only once the image is on screen

    /// Reproduces a bug where showing a story marked it seen straight away, before its image
    /// (or anything but a placeholder) was on screen.
    @Test func storyIsNotSeenUntilItsImageLoads() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, store: store)

        vm.markCurrentStoryViewedIfImageLoaded()

        #expect(vm.viewedStoryIDs.isEmpty)
        #expect(store.viewedStoryIDs.isEmpty)

        vm.markStoryImageLoaded(vm.currentStory.id)

        #expect(vm.viewedStoryIDs == ["user-1-story-1"])
        #expect(store.viewedStoryIDs == ["user-1-story-1"])
    }

    /// Offline, every image fails, the gate releases and the viewer runs on. None of those
    /// placeholders should count as seen.
    @Test func storiesWhoseImagesFailAreNotSeen() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 2), initialUserIndex: 0, store: store)

        vm.markCurrentStoryViewedIfImageLoaded()
        vm.markStoryImageFailed(vm.currentStory.id)
        #expect(vm.showNextStory() == false)
        vm.markCurrentStoryViewedIfImageLoaded()
        vm.markStoryImageFailed(vm.currentStory.id)

        #expect(vm.currentStoryIndex == 1)
        #expect(vm.viewedStoryIDs.isEmpty)
        #expect(store.viewedStoryIDs.isEmpty)
    }

    /// An image that loaded before its story became current (a neighbouring face, or the same
    /// URL shown earlier) won't report loading again, so becoming current must mark it seen.
    @Test func storyLoadedAheadOfTimeIsSeenWhenItBecomesCurrent() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 2), initialUserIndex: 0, store: store)

        vm.markStoryImageLoaded("user-1-story-2")
        #expect(vm.viewedStoryIDs.isEmpty) // not on screen yet

        #expect(vm.showNextStory() == false)
        vm.markCurrentStoryViewedIfImageLoaded()

        #expect(vm.viewedStoryIDs == ["user-1-story-2"])
        #expect(store.viewedStoryIDs == ["user-1-story-2"])
    }

    // MARK: Accessibility

    @Test func accessibilityLabelNamesUserPositionAndAge() {
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 3), initialUserIndex: 0)
        let now = Fixture.story("any").createdAt.addingTimeInterval(5 * 3600)
        let posted = RelativeDateTimeFormatter().localizedString(
            for: vm.currentStory.createdAt,
            relativeTo: now
        )

        #expect(vm.currentStoryAccessibilityLabel(relativeTo: now) == "user-1, story 1 of 3, \(posted)")

        #expect(vm.showNextStory() == false)
        #expect(vm.currentStoryAccessibilityLabel(relativeTo: now) == "user-1, story 2 of 3, \(posted)")
    }

    @Test func accessibilityLabelIsEmptyWithoutStories() {
        let vm = StoryViewModel(users: [Fixture.user("user-1", storyCount: 0)], initialUserIndex: 0)

        #expect(vm.currentStoryAccessibilityLabel() == "")
    }

    // MARK: Snapshot on open

    /// The viewer copies seen/liked state when it opens, so writes that reach the store from
    /// elsewhere afterwards neither change its sets nor re-render it.
    @Test func viewerKeepsItsSnapshotWhenTheStoreChanges() {
        let store = StoryStateStore.inMemory()
        let vm = StoryViewModel(users: Fixture.users(2, storiesEach: 2), initialUserIndex: 0, store: store)

        let fired = observationFires(tracking: { (vm.viewedStoryIDs, vm.likedStoryIDs) }) {
            store.markViewed(Fixture.story("user-2-story-1"))
            store.setLiked(Fixture.story("user-1-story-1"), liked: true)
        }

        #expect(fired == false)
        #expect(vm.viewedStoryIDs.isEmpty)
        #expect(vm.isCurrentStoryLiked == false)
        #expect(vm.displayStoryIndex(forUserAt: 1) == 0) // neighbour face still uses the snapshot
    }

    @Test func viewerWritesStillReachTheStoreAndItsObservers() {
        let store = StoryStateStore.inMemory()
        let user = Fixture.user("user-1", storyCount: 1)
        let vm = StoryViewModel(users: [user], initialUserIndex: 0, store: store)

        let railFired = observationFires(tracking: { store.hasUnviewedStory(for: user) }) {
            vm.markCurrentStoryViewed()
        }

        #expect(railFired)
        #expect(store.hasUnviewedStory(for: user) == false)
    }

    // MARK: Observation

    @Test func progressTickNotifiesObservers() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0)
        vm.markStoryImageLoaded(vm.currentStory.id)

        let fired = observationFires(tracking: { vm.progress }) {
            _ = vm.advanceProgress()
        }

        #expect(fired)
    }

    @Test func imageLoadGateDoesNotReRenderTheViewer() {
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 2), initialUserIndex: 0)

        // Warming a story that isn't on screen only touches the ignored load-gate sets.
        let fired = observationFires(tracking: {
            (vm.progress, vm.currentStoryIndex, vm.viewedStoryIDs, vm.isPaused)
        }) {
            vm.markStoryImageLoaded("user-1-story-2")
            vm.markStoryImageFailed("user-1-story-2")
        }

        #expect(fired == false)
    }

    @Test func messageIsObservableAndWritable() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0)

        let fired = observationFires(tracking: { vm.message }) {
            vm.message = "hi"
        }

        #expect(fired)
        #expect(vm.message == "hi")
    }
}
