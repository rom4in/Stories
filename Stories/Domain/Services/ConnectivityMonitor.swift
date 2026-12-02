import Foundation

/// Answers "is there a network path right now?" so loading can fail fast with
/// `StoryLoadError.offline` instead of waiting for a request to time out.
///
/// A `true` answer doesn't guarantee internet access (a captive portal still counts as
/// connected), so callers must still map request failures through `StoryLoadError`.
nonisolated protocol ConnectivityMonitor: Sendable {
    func isConnected() async -> Bool
}
