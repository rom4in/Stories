import Foundation

/// Answers "is there a network path right now?" so loading can fail fast with
/// `StoryLoadError.offline` instead of waiting for a request to time out, and reports
/// changes so a failed load can recover by itself when the connection returns.
///
/// A `true` answer doesn't guarantee internet access (a captive portal still counts as
/// connected), so callers must still map request failures through `StoryLoadError`.
nonisolated protocol ConnectivityMonitor: Sendable {
    func isConnected() async -> Bool

    /// Whether there's a network path, starting with the current state and then each time the
    /// system reports a change. The same value can arrive more than once in a row (for example
    /// when switching between Wi-Fi and cellular), so callers should react to transitions.
    /// Monitoring stops when the consuming task is cancelled or stops iterating.
    func connectivityUpdates() -> AsyncStream<Bool>
}
