import Foundation
import Observation
import os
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

/// A `ConnectivityMonitor` the test controls, so it can simulate being offline and coming
/// back online without touching the real network state.
///
/// `isConnected()` answers the current value. `connectivityUpdates()` returns one stream,
/// created up front, so values sent before anything iterates it are buffered rather than lost.
/// Call `finishUpdates()` after the last `send(_:)` to let the consumer's loop end, which
/// makes "wait until it has handled every update" deterministic.
nonisolated final class StubConnectivityMonitor: ConnectivityMonitor {
    private let connected: OSAllocatedUnfairLock<Bool>
    private let terminated = OSAllocatedUnfairLock(initialState: false)
    private let updates: AsyncStream<Bool>
    private let continuation: AsyncStream<Bool>.Continuation

    init(connected: Bool) {
        self.connected = OSAllocatedUnfairLock(initialState: connected)
        (updates, continuation) = AsyncStream.makeStream(of: Bool.self)
        continuation.onTermination = { [terminated] _ in
            terminated.withLock { $0 = true }
        }
    }

    /// Whether the updates stream has ended, either through `finishUpdates()` or because the
    /// consumer stopped (its task was cancelled).
    var updatesTerminated: Bool { terminated.withLock { $0 } }

    func isConnected() async -> Bool { connected.withLock { $0 } }

    func connectivityUpdates() -> AsyncStream<Bool> { updates }

    /// Changes what `isConnected()` answers and reports it on the updates stream.
    func send(_ isConnected: Bool) {
        connected.withLock { $0 = isConnected }
        continuation.yield(isConnected)
    }

    func finishUpdates() {
        continuation.finish()
    }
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
