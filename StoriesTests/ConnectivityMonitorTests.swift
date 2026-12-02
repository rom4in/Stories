import Network
import Testing
@testable import Stories

/// Which network path states let a load go ahead, plus the stub later view-model tests use
/// to simulate being offline.
struct ConnectivityMonitorTests {

    @Test func satisfiedPathIsConnected() {
        #expect(NetworkConnectivityMonitor.isConnected(.satisfied))
    }

    @Test func unsatisfiedPathIsOffline() {
        #expect(!NetworkConnectivityMonitor.isConnected(.unsatisfied))
    }

    /// A path that comes up on demand (e.g. VPN on demand) must not block the request
    /// that would bring it up.
    @Test func pathThatRequiresConnectionIsConnected() {
        #expect(NetworkConnectivityMonitor.isConnected(.requiresConnection))
    }

    /// The answer depends on the machine running the tests, so this only checks that the
    /// real monitor reports a path and returns, rather than hanging or resuming twice.
    /// `NWPathMonitor` reads local interface state and sends no network traffic.
    @Test(.timeLimit(.minutes(1)))
    func liveMonitorAnswers() async {
        let monitor: some ConnectivityMonitor = .live
        _ = await monitor.isConnected()
        _ = await monitor.isConnected()
    }

    @Test(arguments: [true, false])
    func stubReportsWhatItWasGiven(connected: Bool) async {
        #expect(await StubConnectivityMonitor(connected: connected).isConnected() == connected)
    }
}
