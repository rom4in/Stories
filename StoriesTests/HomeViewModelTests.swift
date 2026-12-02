import Observation
import Testing
@testable import Stories

/// Loading, pagination, and the rail/viewer alignment math that keeps the home story rail
/// in sync with the currently shown user.
@MainActor
struct HomeViewModelTests {

    // MARK: Loading

    @Test func loadUsersPopulatesUsersAndSeedsRail() async {
        let users = Fixture.users(3)
        let vm = HomeViewModel(loadStories: LoadStoriesUseCase(execute: { users }))

        await vm.loadUsers()

        #expect(vm.users.count == 3)
        #expect(vm.loadingError == nil)
        #expect(vm.items.count == 9)          // 3 users × 3 seeded pages
        #expect(vm.items.map(\.id) == Array(0..<9))
    }

    @Test func loadUsersOnlyHitsTheSourceOnce() async {
        let counter = LoadCounter()
        let users = Fixture.users(2)
        let vm = HomeViewModel(loadStories: LoadStoriesUseCase(execute: {
            counter.record()
            return users
        }))

        await vm.loadUsers()
        await vm.loadUsers()

        #expect(counter.calls == 1)
    }

    @Test func loadUsersSurfacesErrorAndLeavesRailEmpty() async {
        let vm = HomeViewModel(loadStories: LoadStoriesUseCase(execute: { throw TestError.load }))

        await vm.loadUsers()

        #expect(vm.loadingError != nil)
        #expect(vm.users.isEmpty)
        #expect(vm.items.isEmpty)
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
        let vm = HomeViewModel(loadStories: LoadStoriesUseCase(execute: { [] }))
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
        let vm = HomeViewModel(loadStories: LoadStoriesUseCase(execute: { users }))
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

    // MARK: Helpers

    private func loadedViewModel(userCount: Int) async -> HomeViewModel {
        let users = Fixture.users(userCount)
        let vm = HomeViewModel(loadStories: LoadStoriesUseCase(execute: { users }))
        await vm.loadUsers()
        return vm
    }
}
