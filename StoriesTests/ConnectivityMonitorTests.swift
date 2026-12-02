import Network
import Testing
@testable import Stories

/// Which network path states let a load go ahead, that the live monitor answers and streams
/// without hanging, plus the stub later view-model tests use to simulate connectivity changes.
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

    /// The stream reports the current path straight away, and breaking out of the loop ends
    /// it (and cancels the underlying `NWPathMonitor`) instead of hanging.
    @Test(.timeLimit(.minutes(1)))
    func liveMonitorStreamsTheCurrentPath() async {
        let monitor: some ConnectivityMonitor = .live
        var received = 0
        for await _ in monitor.connectivityUpdates() {
            received += 1
            break
        }
        #expect(received == 1)
    }

    @Test(arguments: [true, false])
    func stubReportsWhatItWasGiven(connected: Bool) async {
        #expect(await StubConnectivityMonitor(connected: connected).isConnected() == connected)
    }

    @Test func stubSendUpdatesAnswerAndStream() async {
        let stub = StubConnectivityMonitor(connected: false)
        stub.send(true)
        stub.finishUpdates()

        var updates: [Bool] = []
        for await update in stub.connectivityUpdates() { updates.append(update) }

        #expect(updates == [true])
        #expect(await stub.isConnected())
        #expect(stub.updatesTerminated)
    }
}
