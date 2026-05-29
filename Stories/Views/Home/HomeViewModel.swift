import Combine
import CoreGraphics
import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var users: [User] = []
    @Published private(set) var items: [InfiniteStoryItem] = []
    @Published private(set) var isLoadingPage = false
    @Published private(set) var loadingError: String?
    @Published var selectedStoryItem: InfiniteStoryItem?
    @Published var heroContent: StoryHeroContent?

    private let loadStories: LoadStoriesUseCase
    private let initialPageCount = 3

    init(loadStories: LoadStoriesUseCase = .live) {
        self.loadStories = loadStories
    }

    func loadUsers() async {
        guard users.isEmpty else { return }

        do {
            let loadedUsers = try await loadStories.execute()
            users = loadedUsers
            seedInitialItems(from: loadedUsers)
            loadingError = nil
        } catch {
            loadingError = error.localizedDescription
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

    func openStory(_ item: InfiniteStoryItem, viewedStoryIDs: Set<String>, sourceFrame: CGRect) {
        guard !users.isEmpty else { return }
        _ = sourceFrame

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

    private func seedInitialItems(from users: [User]) {
        items = InfiniteStoryItems.makePage(
            startIndex: 0,
            count: users.count * initialPageCount,
            from: users
        )
    }

    private static func firstUnviewedStoryIndex(in user: User, viewedStoryIDs: Set<String>) -> Int {
        user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
    }
}
