import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    /// Where loading the stories stands. The view shows the placeholder rail while `idle` or
    /// `loading`, the stories once `loaded`, and an error message when `failed`.
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(StoryLoadError)
    }

    private(set) var loadState: LoadState = .idle
    private(set) var users: [User] = []
    private(set) var items: [InfiniteStoryItem] = []
    private(set) var isLoadingPage = false
    var selectedStoryItem: InfiniteStoryItem?
    var heroContent: StoryHeroContent?

    @ObservationIgnored private let loadStories: LoadStoriesUseCase
    @ObservationIgnored private let connectivity: any ConnectivityMonitor
    @ObservationIgnored private let initialPageCount = 3

    init(
        loadStories: LoadStoriesUseCase = .live,
        connectivity: any ConnectivityMonitor = .live
    ) {
        self.loadStories = loadStories
        self.connectivity = connectivity
    }

    /// Loads the stories the first time it's called. Does nothing once they're loaded, while
    /// a load is running, or after a failure (use `retry()` for that).
    func loadUsers() async {
        guard loadState == .idle else { return }
        await load()
    }

    /// Loads again after a failure. Does nothing while a load is running or once loaded.
    func retry() async {
        guard case .failed = loadState else { return }
        await load()
    }

    /// Retries a failed load when the network comes back, so launching offline recovers by
    /// itself once the connection returns. Only connection failures (offline, timeout) are
    /// retried, and only when the path changes to connected, not on every update that repeats
    /// it, so a connected path that still can't reach the server doesn't retry in a loop.
    /// Runs until the calling task is cancelled; call it from the view's `.task`.
    func observeConnectivity() async {
        var wasConnected: Bool?
        for await isConnected in connectivity.connectivityUpdates() {
            let becameConnected = isConnected && wasConnected != true
            wasConnected = isConnected
            guard becameConnected, shouldRetryOnReconnect else { continue }
            await retry()
        }
    }

    private var shouldRetryOnReconnect: Bool {
        guard case .failed(let error) = loadState else { return false }
        return error.isRecoverableByReconnecting
    }

    /// Checks connectivity first so being offline fails at once instead of waiting for the
    /// request to time out. A cancelled load (the view went away) goes back to `idle` rather
    /// than showing an error, so the next `loadUsers()` starts over.
    private func load() async {
        loadState = .loading

        guard await connectivity.isConnected() else {
            loadState = .failed(.offline)
            return
        }

        do {
            let loadedUsers = try await loadStories.execute()
            users = loadedUsers
            seedInitialItems(from: loadedUsers)
            loadState = .loaded
        } catch is CancellationError {
            loadState = .idle
        } catch {
            loadState = .failed(StoryLoadError(error))
        }
    }

    func appendPageIfNeeded(after item: InfiniteStoryItem) {
        guard !users.isEmpty, !isLoadingPage else { return }
        guard item.id >= items.count - users.count else { return }

        isLoadingPage = true
        defer { isLoadingPage = false }

        items.append(
            contentsOf: InfiniteStoryItems.makePage(
                startIndex: items.count,
                count: users.count,
                from: users
            )
        )
    }

    func openStory(_ item: InfiniteStoryItem, viewedStoryIDs: Set<String>) {
        guard !users.isEmpty else { return }

        let user = item.user
        let firstUnviewed = Self.firstUnviewedStoryIndex(in: user, viewedStoryIDs: viewedStoryIDs)
        let storyURL = user.stories.indices.contains(firstUnviewed)
            ? user.stories[firstUnviewed].imageURL
            : user.avatarImageURL

        heroContent = StoryHeroContent(avatarImageURL: user.avatarImageURL, storyImageURL: storyURL)
        selectedStoryItem = item
    }

    func resetSelection() {
        selectedStoryItem = nil
        heroContent = nil
    }

    func storyInitialIndex() -> Int {
        guard let id = selectedStoryItem?.id, !users.isEmpty else { return 0 }
        return id % users.count
    }

    @discardableResult
    func retargetSelection(toCurrentUserIndex currentUserIndex: Int) -> InfiniteStoryItem? {
        guard
            users.indices.contains(currentUserIndex),
            let selectedStoryItem
        else { return nil }

        let selectedUserIndex = selectedStoryItem.id % users.count
        let targetID = selectedStoryItem.id + currentUserIndex - selectedUserIndex

        if targetID >= 0 {
            appendPagesUntilItemExists(withID: targetID)
            if items.indices.contains(targetID) {
                let item = items[targetID]
                self.selectedStoryItem = item
                return item
            }
        }

        guard let item = items.first(where: { $0.id % users.count == currentUserIndex }) else {
            return nil
        }
        self.selectedStoryItem = item
        return item
    }

    private func seedInitialItems(from users: [User]) {
        items = InfiniteStoryItems.makePage(
            startIndex: 0,
            count: users.count * initialPageCount,
            from: users
        )
    }

    private func appendPagesUntilItemExists(withID itemID: Int) {
        guard !users.isEmpty else { return }

        while itemID >= items.count {
            items.append(
                contentsOf: InfiniteStoryItems.makePage(
                    startIndex: items.count,
                    count: users.count,
                    from: users
                )
            )
        }
    }

    private static func firstUnviewedStoryIndex(in user: User, viewedStoryIDs: Set<String>) -> Int {
        user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
    }
}
