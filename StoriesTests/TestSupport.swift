import Foundation
@testable import Stories

/// Deterministic fixtures so tests read as "given these users…" without each one
/// hand-building `User`/`Story` trees. Marked `nonisolated` because these only touch
/// Sendable value types and are called from both `@MainActor` tests and the
/// non-isolated `LoadStoriesUseCase`/`StoryStateUseCases` closures.
enum Fixture {
    nonisolated static func story(_ id: String, createdAt: Date = Date(timeIntervalSince1970: 0)) -> Story {
        Story(id: id, imageURL: URL(string: "https://example.com/\(id).jpg")!, createdAt: createdAt)
    }

    nonisolated static func user(_ id: String, storyCount: Int = 2) -> User {
        let stories = (0..<storyCount).map { story("\(id)-story-\($0 + 1)") }
        return User(
            id: id,
            username: id,
            displayName: id.capitalized,
            avatarImageURL: URL(string: "https://example.com/\(id)-avatar.jpg")!,
            stories: stories
        )
    }

    nonisolated static func users(_ count: Int, storiesEach: Int = 2) -> [User] {
        (1...count).map { user("user-\($0)", storyCount: storiesEach) }
    }
}

/// A test double for `StoryStateUseCases` that records every persistence side effect,
/// so a test can assert the view model actually reaches for the store (and with what)
/// without standing up SwiftData. `nonisolated` so its mutable state can be written
/// from the non-isolated use-case closures the view model invokes.
nonisolated final class RecordingStateStore {
    private(set) var markedViewed: [Story] = []
    private(set) var likeCalls: [(story: Story, liked: Bool)] = []

    func useCases() -> StoryStateUseCases {
        // These closures are nonisolated, so they record the whole `Story` value (a Sendable
        // move) rather than touching its main-actor-isolated `id` here; tests read `.id` back
        // from their own @MainActor context.
        StoryStateUseCases(
            hasUnviewedStory: { _, _ in true }, // never invoked by the viewer; the rail computes this
            markViewed: { [self] story in markedViewed.append(story) },
            setLiked: { [self] story, liked in likeCalls.append((story, liked)) }
        )
    }
}

/// Counts how many times the load closure runs, to prove `HomeViewModel` only hits
/// the data source once.
nonisolated final class LoadCounter {
    private(set) var calls = 0
    func record() { calls += 1 }
}

enum TestError: Error { case load }
