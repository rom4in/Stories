import Foundation
import Network
import os

/// `ConnectivityMonitor` backed by `NWPathMonitor`.
///
/// Each check starts a short-lived monitor, takes the first path it reports and cancels it.
/// That first update arrives almost immediately, and nothing keeps running between loads.
nonisolated struct NetworkConnectivityMonitor: ConnectivityMonitor {
    private static let queue = DispatchQueue(label: "Stories.NetworkConnectivityMonitor")

    func isConnected() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            // Guards against a second path update arriving before `cancel()` takes effect,
            // which would resume the continuation twice and crash.
            let resumed = OSAllocatedUnfairLock(initialState: false)
            monitor.pathUpdateHandler = { path in
                let isFirst = resumed.withLock { resumed in
                    defer { resumed = true }
                    return !resumed
                }
                guard isFirst else { return }
                monitor.cancel()
                continuation.resume(returning: Self.isConnected(path.status))
            }
            monitor.start(queue: Self.queue)
        }
    }

    /// Whether a path status is worth attempting a request on.
    ///
    /// `.requiresConnection` counts as connected: the path isn't up yet, but making a
    /// request can bring it up (for example VPN on demand). If it doesn't, the request
    /// fails and still surfaces as `.offline`.
    static func isConnected(_ status: NWPath.Status) -> Bool {
        switch status {
        case .satisfied, .requiresConnection:
            true
        case .unsatisfied:
            false
        @unknown default:
            false
        }
    }
}

extension ConnectivityMonitor where Self == NetworkConnectivityMonitor {
    /// The real monitor, so call sites can default to `connectivity: .live`.
    nonisolated static var live: NetworkConnectivityMonitor { NetworkConnectivityMonitor() }
}
