import Foundation
import Testing
@testable import Stories

/// `LoadStoriesUseCase` wiring: it passes a repository's result straight through, the preview
/// data is something a preview can show, and the bundled `stories.json` is gone for good.
struct LoadStoriesUseCaseTests {

    /// A repository with a fixed result, counting how often it's asked.
    nonisolated private final class StubRepository: StoryRepository, @unchecked Sendable {
        let result: Result<[User], any Error>
        private(set) var calls = 0

        init(_ result: Result<[User], any Error>) { self.result = result }

        func loadUsers() async throws -> [User] {
            calls += 1
            return try result.get()
        }
    }

    @Test func passesTheRepositorysUsersThrough() async throws {
        let users = Fixture.users(3)
        let repository = StubRepository(.success(users))

        let loaded = try await LoadStoriesUseCase(repository: repository).execute()

        #expect(loaded == users)
        #expect(repository.calls == 1)
    }

    @Test func callsTheRepositoryOnEveryExecute() async throws {
        let repository = StubRepository(.success(Fixture.users(1)))
        let useCase = LoadStoriesUseCase(repository: repository)

        _ = try await useCase.execute()
        _ = try await useCase.execute()

        #expect(repository.calls == 2)
    }

    /// No fallback data: a failed load reaches the caller unchanged.
    @Test func passesTheRepositorysErrorThrough() async {
        let repository = StubRepository(.failure(StoryLoadError.offline))

        await #expect(throws: StoryLoadError.offline) {
            try await LoadStoriesUseCase(repository: repository).execute()
        }
    }

    @Test func previewLoadsThePreviewUsers() async throws {
        let loaded = try await LoadStoriesUseCase.preview.execute()

        #expect(loaded == User.previews)
    }

    /// Previews show an avatar ring and open a story for every user, so each needs a story,
    /// and IDs must be unique for `ForEach` and seen/liked state.
    @Test func previewUsersAreUsableInPreviews() {
        let users = User.previews

        #expect(users.count > 1)
        #expect(users.allSatisfy { !$0.stories.isEmpty })
        #expect(Set(users.map(\.id)).count == users.count)
        let storyIDs = users.flatMap(\.stories).map(\.id)
        #expect(Set(storyIDs).count == storyIDs.count)
        #expect(User.preview == users[0])
    }

    /// Stories come only from the server: the app must not ship a bundled copy to fall back on.
    @Test func appBundleHasNoStoriesJSON() {
        let appBundle = Bundle(for: StoryStateStore.self)

        #expect(appBundle.bundleURL.pathExtension == "app")
        #expect(appBundle.url(forResource: "stories", withExtension: "json") == nil)
    }
}
