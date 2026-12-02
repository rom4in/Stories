import Foundation
import Observation
@testable import Stories

/// Deterministic fixtures so tests read as "given these users…" without each one
/// hand-building `User`/`Story` trees. Marked `nonisolated` because these only touch
/// Sendable value types and are called from both `@MainActor` tests and the
/// non-isolated `LoadStoriesUseCase` closures.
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

/// Counts how many times the load closure runs, to prove `HomeViewModel` only hits
/// the data source once.
nonisolated final class LoadCounter {
    private(set) var calls = 0
    func record() { calls += 1 }
}

enum TestError: Error { case load }

/// A `ConnectivityMonitor` with a fixed answer, so tests can simulate being offline
/// without touching the real network state.
nonisolated struct StubConnectivityMonitor: ConnectivityMonitor {
    var connected: Bool
    func isConnected() async -> Bool { connected }
}

/// An `HTTPClient` that answers from a closure, for testing callers without a `URLSession`.
nonisolated struct StubHTTPClient: HTTPClient {
    typealias Respond = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    var respond: Respond

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await respond(request)
    }
}

/// Set from `withObservationTracking`'s `@Sendable` `onChange`, which runs synchronously on the
/// mutating thread (the main actor in these tests), so the unchecked conformance is safe here.
nonisolated final class ObservationFlag: @unchecked Sendable {
    private(set) var fired = false
    func fire() { fired = true }
}

/// Whether `mutate` notifies an observer that read whatever `read` touches — the same signal
/// SwiftUI uses to re-render a view whose body made those reads.
func observationFires<T>(tracking read: () -> T, when mutate: () -> Void) -> Bool {
    let flag = ObservationFlag()
    withObservationTracking {
        _ = read()
    } onChange: {
        flag.fire()
    }
    mutate()
    return flag.fired
}
