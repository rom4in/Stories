import Foundation
import Observation
import Testing
@testable import Stories

/// Loading, pagination, and the rail/viewer alignment math that keeps the home story rail
/// in sync with the currently shown user.
@MainActor
struct HomeViewModelTests {

    // MARK: Loading

    @Test func startsIdle() {
        let vm = makeViewModel { [] }
        #expect(vm.loadState == .idle)
    }

    @Test func loadUsersPopulatesUsersAndSeedsRail() async {
        let users = Fixture.users(3)
        let vm = makeViewModel { users }

        await vm.loadUsers()

        #expect(vm.loadState == .loaded)
        #expect(vm.users.count == 3)
        #expect(vm.items.count == 9)          // 3 users × 3 seeded pages
        #expect(vm.items.map(\.id) == Array(0..<9))
    }

    @Test func loadUsersOnlyHitsTheSourceOnce() async {
        let counter = LoadCounter()
        let users = Fixture.users(2)
        let vm = makeViewModel {
            counter.record()
            return users
        }

        await vm.loadUsers()
        await vm.loadUsers()

        #expect(counter.calls == 1)
    }

    @Test func loadUsersSurfacesErrorAndLeavesRailEmpty() async {
        let vm = makeViewModel { throw StoryLoadError.server(statusCode: 500) }

        await vm.loadUsers()

        #expect(vm.loadState == .failed(.server(statusCode: 500)))
        #expect(vm.users.isEmpty)
        #expect(vm.items.isEmpty)
    }

    /// Errors that aren't already a `StoryLoadError` are mapped onto one, so the view only
    /// ever has to handle the domain cases.
    @Test(arguments: [
        (URLError(.timedOut) as any Error, StoryLoadError.timeout),
        (URLError(.notConnectedToInternet) as any Error, StoryLoadError.offline),
        (TestError.load as any Error, StoryLoadError.unknown),
    ])
    func loadUsersMapsThrownErrors(thrown: any Error, expected: StoryLoadError) async {
        let vm = makeViewModel { throw thrown }

        await vm.loadUsers()

        #expect(vm.loadState == .failed(expected))
    }

    // MARK: Connectivity

    @Test func offlineFailsWithoutHittingTheSource() async {
        let counter = LoadCounter()
        let vm = makeViewModel(connected: false) {
            counter.record()
            return Fixture.users(2)
        }

        await vm.loadUsers()

        #expect(vm.loadState == .failed(.offline))
        #expect(counter.calls == 0)
        #expect(vm.users.isEmpty)
    }

    // MARK: Retry

    @Test func retryAfterFailureLoadsAgain() async {
        let counter = LoadCounter()
        let users = Fixture.users(2)
        let vm = makeViewModel {
            counter.record()
            if counter.calls == 1 { throw StoryLoadError.timeout }
            return users
        }

        await vm.loadUsers()
        #expect(vm.loadState == .failed(.timeout))

        await vm.retry()

        #expect(vm.loadState == .loaded)
        #expect(vm.users.count == 2)
        #expect(counter.calls == 2)
    }

    /// `loadUsers()` runs from the view's `.task`, which fires again whenever the view
    /// reappears; that must not quietly retry a failure the user hasn't asked to retry.
    @Test func loadUsersDoesNotRetryAFailure() async {
        let counter = LoadCounter()
        let vm = makeViewModel {
            counter.record()
            throw StoryLoadError.timeout
        }

        await vm.loadUsers()
        await vm.loadUsers()

        #expect(counter.calls == 1)
    }

    @Test func retryDoesNothingOnceLoaded() async {
        let counter = LoadCounter()
        let users = Fixture.users(2)
        let vm = makeViewModel {
            counter.record()
            return users
        }

        await vm.loadUsers()
        await vm.retry()

        #expect(counter.calls == 1)
        #expect(vm.loadState == .loaded)
    }

    @Test func secondLoadWhileLoadingIsIgnored() async {
        let counter = LoadCounter()
        let users = Fixture.users(2)
        let (release, releaseContinuation) = AsyncStream<Void>.makeStream()
        let vm = makeViewModel {
            counter.record()
            for await _ in release { break }
            return users
        }

        let first = Task { await vm.loadUsers() }
        while vm.loadState != .loading { await Task.yield() }

        await vm.loadUsers()
        await vm.retry()
        #expect(vm.loadState == .loading)

        releaseContinuation.yield()
        releaseContinuation.finish()
        await first.value

        #expect(counter.calls == 1)
        #expect(vm.loadState == .loaded)
    }

    /// A load cancelled because the view went away isn't an error worth showing; the next
    /// `loadUsers()` starts over.
    @Test func cancelledLoadReturnsToIdle() async {
        let counter = LoadCounter()
        let users = Fixture.users(2)
        let vm = makeViewModel {
            counter.record()
            if counter.calls == 1 { throw CancellationError() }
            return users
        }

        await vm.loadUsers()
        #expect(vm.loadState == .idle)

        await vm.loadUsers()
        #expect(vm.loadState == .loaded)
    }

    // MARK: Pagination

    @Test func appendPageGrowsListNearTheEnd() async {
        let vm = await loadedViewModel(userCount: 3) // items 0..<9
        let last = vm.items.last!

        vm.appendPageIfNeeded(after: last)

        #expect(vm.items.count == 12)
    }

    @Test func appendPageIgnoresItemsFarFromTheEnd() async {
        let vm = await loadedViewModel(userCount: 3)
        let first = vm.items.first!

        vm.appendPageIfNeeded(after: first)

        #expect(vm.items.count == 9)
    }

    @Test func appendPageDoesNothingBeforeUsersLoad() {
        let vm = makeViewModel { [] }
        vm.appendPageIfNeeded(after: InfiniteStoryItem(id: 0, user: Fixture.user("ghost")))
        #expect(vm.items.isEmpty)
    }

    // MARK: Rail ↔ viewer alignment

    @Test func storyInitialIndexWrapsByUserCount() async {
        let vm = await loadedViewModel(userCount: 3)
        vm.openStory(vm.items[7], viewedStoryIDs: []) // id 7

        #expect(vm.storyInitialIndex() == 1) // 7 % 3
    }

    @Test func openStorySetsSelectionAndHeroContent() async {
        let vm = await loadedViewModel(userCount: 3)
        let item = vm.items[4]

        vm.openStory(item, viewedStoryIDs: [])

        #expect(vm.selectedStoryItem?.id == item.id)
        #expect(vm.heroContent != nil)
    }

    /// Whatever user the viewer scrolls to, retargeting must land on a rail item for *that*
    /// same user (id ≡ userIndex modulo the dataset), so the hero animation collapses back
    /// onto the right avatar.
    @Test func retargetSelectionLandsOnRequestedUser() async {
        let vm = await loadedViewModel(userCount: 3)
        vm.openStory(vm.items[1], viewedStoryIDs: [])

        for requestedUserIndex in [0, 1, 2] {
            let item = vm.retargetSelection(toCurrentUserIndex: requestedUserIndex)
            #expect((item?.id ?? -1) % 3 == requestedUserIndex)
            #expect(vm.selectedStoryItem?.id == item?.id)
        }
    }

    // MARK: Observation

    @Test func loadingNotifiesRailObservers() async {
        let users = Fixture.users(2)
        let vm = makeViewModel { users }
        let flag = ObservationFlag()
        withObservationTracking {
            _ = vm.items
        } onChange: {
            flag.fire()
        }

        await vm.loadUsers()

        #expect(flag.fired)
    }

    @Test func openingAndResettingNotifySelectionObservers() async {
        let vm = await loadedViewModel(userCount: 3)

        let opened = observationFires(tracking: { vm.selectedStoryItem }) {
            vm.openStory(vm.items[2], viewedStoryIDs: [])
        }
        let reset = observationFires(tracking: { vm.heroContent }) {
            vm.resetSelection()
        }

        #expect(opened)
        #expect(reset)
    }

    @Test func loadingNotifiesLoadStateObservers() async {
        let users = Fixture.users(2)
        let vm = makeViewModel { users }
        let flag = ObservationFlag()
        withObservationTracking {
            _ = vm.loadState
        } onChange: {
            flag.fire()
        }

        await vm.loadUsers()

        #expect(flag.fired)
    }

    // MARK: Helpers

    /// A view model on a stubbed connection, so results never depend on the test machine's
    /// network.
    private func makeViewModel(
        connected: Bool = true,
        execute: @escaping () async throws -> [User]
    ) -> HomeViewModel {
        HomeViewModel(
            loadStories: LoadStoriesUseCase(execute: execute),
            connectivity: StubConnectivityMonitor(connected: connected)
        )
    }

    private func loadedViewModel(userCount: Int) async -> HomeViewModel {
        let users = Fixture.users(userCount)
        let vm = makeViewModel { users }
        await vm.loadUsers()
        return vm
    }
}
