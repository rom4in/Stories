import Foundation
import Testing
@testable import Stories

/// `URLSessionHTTPClient` against a stub `URLProtocol`: what it returns, what it throws, and
/// that it never caches. No request leaves the process.
struct HTTPClientTests {

    /// A client with the app's real no-cache settings, answering from `StubURLProtocol`.
    private func makeClient() -> URLSessionHTTPClient {
        URLSessionHTTPClient(configuration: StubURLProtocol.install(in: URLSessionHTTPClient.makeConfiguration()))
    }

    private func stubbed(_ reply: StubURLProtocol.Reply) -> URL {
        let url = StubURLProtocol.uniqueURL()
        StubURLProtocol.stub(url, with: reply)
        return url
    }

    // MARK: Responses

    @Test func returnsBodyAndHTTPResponse() async throws {
        let body = Data(#"{"users":[]}"#.utf8)
        let url = stubbed(.http(statusCode: 200, body: body, headers: ["Content-Type": "text/plain"]))

        let (data, response) = try await makeClient().data(for: URLRequest(url: url))

        #expect(data == body)
        #expect(response.statusCode == 200)
        #expect(response.url == url)
        #expect(response.value(forHTTPHeaderField: "Content-Type") == "text/plain")
    }

    /// Status codes are the caller's call, so error statuses come back instead of throwing.
    @Test(arguments: [404, 500, 503])
    func returnsErrorStatusesWithoutThrowing(statusCode: Int) async throws {
        let url = stubbed(.http(statusCode: statusCode, body: Data("Not Found".utf8)))

        let (data, response) = try await makeClient().data(for: URLRequest(url: url))

        #expect(response.statusCode == statusCode)
        #expect(data == Data("Not Found".utf8))
    }

    @Test func nonHTTPResponseThrowsBadServerResponse() async {
        let url = stubbed(.nonHTTP(body: Data("{}".utf8)))

        let error = await #expect(throws: URLError.self) {
            try await makeClient().data(for: URLRequest(url: url))
        }

        #expect(error?.code == .badServerResponse)
        #expect(StoryLoadError(error!) == .server(statusCode: 0))
    }

    // MARK: Transport failures

    /// Transport errors surface as the original `URLError`, so `StoryLoadError` can tell
    /// offline, timeout and other failures apart.
    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, StoryLoadError.offline),
        (.timedOut, .timeout),
        (.cannotFindHost, .offline),
        (.secureConnectionFailed, .unknown),
    ])
    func transportFailuresPassThrough(code: URLError.Code, expected: StoryLoadError) async {
        let url = stubbed(.failure(code))

        let error = await #expect(throws: URLError.self) {
            try await makeClient().data(for: URLRequest(url: url))
        }

        #expect(error?.code == code)
        #expect(StoryLoadError(error!) == expected)
    }

    // MARK: No caching

    @Test func liveConfigurationNeverCaches() {
        let configuration = URLSessionHTTPClient.makeConfiguration()

        #expect(configuration.urlCache == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(configuration.waitsForConnectivity == false)
        #expect(configuration.timeoutIntervalForRequest == URLSessionHTTPClient.defaultTimeout)
    }

    @Test func customTimeoutIsApplied() {
        #expect(URLSessionHTTPClient.makeConfiguration(timeout: 3).timeoutIntervalForRequest == 3)
    }

    /// A request built with the default cache policy is still sent as a full reload.
    @Test func requestIsSentIgnoringCaches() async throws {
        let url = stubbed(.http(statusCode: 200))
        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad

        _ = try await makeClient().data(for: request)

        let sent = try #require(StubURLProtocol.requests(for: url).first)
        #expect(sent.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
    }

    /// Even when the server says the response may be cached, a second identical request goes
    /// back to the server and sees the new body, the way live posts should.
    @Test func repeatedRequestsAlwaysReachTheServer() async throws {
        let url = stubbed(.http(statusCode: 200, body: Data("first".utf8), headers: ["Cache-Control": "max-age=300"]))
        let client = makeClient()

        let (first, _) = try await client.data(for: URLRequest(url: url))
        StubURLProtocol.stub(url, with: .http(statusCode: 200, body: Data("second".utf8)))
        let (second, _) = try await client.data(for: URLRequest(url: url))

        #expect(first == Data("first".utf8))
        #expect(second == Data("second".utf8))
        #expect(StubURLProtocol.requests(for: url).count == 2)
    }
}
