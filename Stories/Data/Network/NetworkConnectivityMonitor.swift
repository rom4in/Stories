import Foundation
import Network
import os

/// `ConnectivityMonitor` backed by `NWPathMonitor`.
///
/// `isConnected()` starts a short-lived monitor, takes the first path it reports and cancels
/// it; that first update arrives almost immediately. `connectivityUpdates()` keeps a monitor
/// running for as long as the stream is consumed. `NWPathMonitor` is push-based, so it costs
/// nothing between changes and needs no polling.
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

    func connectivityUpdates() -> AsyncStream<Bool> {
        // Only the latest state matters: if the consumer is busy (e.g. retrying), older
        // updates it hasn't read yet are stale.
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                continuation.yield(Self.isConnected(path.status))
            }
            // Runs once when the consumer's task is cancelled or it stops iterating, so the
            // monitor never outlives its stream. AsyncStream drops this closure after calling
            // it, which also breaks the monitor → handler → continuation → monitor cycle.
            continuation.onTermination = { _ in
                monitor.cancel()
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
