import Testing
@testable import Stories

/// The viewer's state machine: where it starts, how the progress timer is gated, how it
/// steps through stories, and how like/viewed state is reflected and persisted.
///
/// Cross-user transitions run through `withAnimation(_:completion:)`. In a headless test the
/// completion's commit — which user becomes active, whether `isTransitioning` has cleared — is
/// not reliably observable (the completion may fire synchronously or not at all), so these tests
/// assert only the synchronously guaranteed contract: the dismiss signal, and that the pager
/// retargets toward the neighbouring user.
@MainActor
struct StoryViewModelTests {

    // MARK: Initial position

    @Test func initClampsOutOfRangeUserIndex() {
        let vm = StoryViewModel(users: Fixture.users(3), initialUserIndex: 99, viewedStoryIDs: [], likedStoryIDs: [])
        #expect(vm.currentUserIndex == 0)
    }

    @Test func initStartsAtFirstUnviewedStory() {
        let users = Fixture.users(1, storiesEach: 3) // user-1-story-1 / -2 / -3
        let vm = StoryViewModel(
            users: users,
            initialUserIndex: 0,
            viewedStoryIDs: ["user-1-story-1"],
            likedStoryIDs: []
        )
        #expect(vm.currentStoryIndex == 1)
    }

    @Test func initReflectsPersistedLikeState() {
        let users = Fixture.users(1)
        let vm = StoryViewModel(
            users: users,
            initialUserIndex: 0,
            viewedStoryIDs: [],
            likedStoryIDs: ["user-1-story-1"]
        )
        #expect(vm.isCurrentStoryLiked)
    }

    // MARK: Progress gating

    @Test func progressHoldsUntilImageIsReady() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])

        #expect(vm.isCurrentStoryReady == false)
        #expect(vm.advanceProgress() == false)
        #expect(vm.progress == 0)

        vm.markStoryImageLoaded(vm.currentStory.id)

        #expect(vm.isCurrentStoryReady)
        #expect(vm.advanceProgress() == false)
        #expect(abs(vm.progress - 0.01) < 1e-9) // step = 0.05 / storyDuration(5.0)
    }

    @Test func failedImageReleasesTheGate() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])

        vm.markStoryImageFailed(vm.currentStory.id)

        #expect(vm.isCurrentStoryReady) // so the viewer never hangs on an image that will never arrive
        _ = vm.advanceProgress()
        #expect(vm.progress > 0)
    }

    @Test func pausedViewerDoesNotAdvance() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])
        vm.markStoryImageLoaded(vm.currentStory.id)
        vm.pause()

        #expect(vm.advanceProgress() == false)
        #expect(vm.progress == 0)
    }

    // MARK: Navigation

    @Test func nextStoryWithinUserAdvancesIndex() {
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 3), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])

        let shouldDismiss = vm.showNextStory()

        #expect(shouldDismiss == false)
        #expect(vm.currentStoryIndex == 1)
        #expect(vm.progress == 0)
    }

    @Test func nextStoryAtTheVeryEndSignalsDismiss() {
        // Single user, single story: nowhere left to go.
        let vm = StoryViewModel(users: Fixture.users(1, storiesEach: 1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])
        #expect(vm.showNextStory() == true)
    }

    @Test func nextStoryFromLastStoryMovesToNextUserInsteadOfDismissing() {
        let vm = StoryViewModel(users: Fixture.users(2, storiesEach: 1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])

        let shouldDismiss = vm.showNextStory()

        #expect(shouldDismiss == false) // there is a next user, so the viewer stays open
        #expect(vm.position == 1)       // the pager retargets toward user index 1
    }

    @Test func previousStoryWithinUserDecrements() {
        let users = Fixture.users(1, storiesEach: 3)
        let vm = StoryViewModel(
            users: users,
            initialUserIndex: 0,
            viewedStoryIDs: ["user-1-story-1", "user-1-story-2"], // starts on story index 2
            likedStoryIDs: []
        )
        #expect(vm.currentStoryIndex == 2)

        vm.showPreviousStory()

        #expect(vm.currentStoryIndex == 1)
    }

    @Test func previousStoryAtTheStartStaysPut() {
        let vm = StoryViewModel(users: Fixture.users(1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])

        vm.showPreviousStory()

        #expect(vm.currentStoryIndex == 0)
        #expect(vm.progress == 0)
    }

    // MARK: Cube faces

    @Test func displayStoryIndexUsesFirstUnviewedForNeighbours() {
        let users = Fixture.users(2, storiesEach: 2)
        let vm = StoryViewModel(
            users: users,
            initialUserIndex: 0,
            viewedStoryIDs: ["user-2-story-1"], // neighbour's first unviewed is index 1
            likedStoryIDs: []
        )
        #expect(vm.displayStoryIndex(forUserAt: 0) == vm.currentStoryIndex)
        #expect(vm.displayStoryIndex(forUserAt: 1) == 1)
    }

    @Test func displayProgressOnlyTracksTheActiveUser() {
        let vm = StoryViewModel(users: Fixture.users(2, storiesEach: 1), initialUserIndex: 0, viewedStoryIDs: [], likedStoryIDs: [])
        vm.markStoryImageLoaded(vm.currentStory.id)
        _ = vm.advanceProgress()

        #expect(vm.displayProgress(forUserAt: 0) == vm.progress)
        #expect(vm.displayProgress(forUserAt: 1) == 0)
    }

    // MARK: Like + viewed persistence

    @Test func toggleLikeFlipsStateAndPersistsBothWays() {
        let store = RecordingStateStore()
        let vm = StoryViewModel(
            users: Fixture.users(1),
            initialUserIndex: 0,
            viewedStoryIDs: [],
            likedStoryIDs: [],
            storyStateUseCases: store.useCases()
        )

        #expect(vm.toggleLike() == true)
        #expect(vm.isCurrentStoryLiked)

        #expect(vm.toggleLike() == false)
        #expect(vm.isCurrentStoryLiked == false)

        #expect(store.likeCalls.map { $0.liked } == [true, false])
        #expect(store.likeCalls.allSatisfy { $0.story.id == "user-1-story-1" })
    }

    @Test func doubleTapLikeOnlyLikesOnce() {
        let store = RecordingStateStore()
        let vm = StoryViewModel(
            users: Fixture.users(1),
            initialUserIndex: 0,
            viewedStoryIDs: [],
            likedStoryIDs: [],
            storyStateUseCases: store.useCases()
        )

        #expect(vm.like() == true)  // first double tap likes
        #expect(vm.like() == false) // a second double tap must not unlike

        #expect(vm.isCurrentStoryLiked)
        #expect(store.likeCalls.count == 1)
    }

    @Test func markingViewedUpdatesStateAndPersists() {
        let store = RecordingStateStore()
        let vm = StoryViewModel(
            users: Fixture.users(1),
            initialUserIndex: 0,
            viewedStoryIDs: [],
            likedStoryIDs: [],
            storyStateUseCases: store.useCases()
        )

        vm.markCurrentStoryViewed()

        #expect(vm.viewedStoryIDs.contains("user-1-story-1"))
        #expect(store.markedViewed.map { $0.id } == ["user-1-story-1"])
    }
}
