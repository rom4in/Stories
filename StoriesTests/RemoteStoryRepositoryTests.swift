import Foundation
import os
import Testing
@testable import Stories

/// `RemoteStoryRepository`: what counts as success, and that every failure reaches the caller
/// as a `StoryLoadError`. Uses an in-memory `HTTPClient`, plus a couple of end-to-end checks
/// through `URLSessionHTTPClient` and `StubURLProtocol`. No request leaves the process.
struct RemoteStoryRepositoryTests {

    private let endpoint = StoryEndpoint(baseURL: URL(string: "https://stub.test/api/")!, path: "v1/stories.json")

    private func repository(_ respond: @escaping StubHTTPClient.Respond) -> RemoteStoryRepository {
        RemoteStoryRepository(client: StubHTTPClient(respond: respond), endpoint: endpoint)
    }

    private func repository(statusCode: Int, body: Data) -> RemoteStoryRepository {
        repository { request in (body, Self.response(for: request, statusCode: statusCode)) }
    }

    nonisolated private static func response(for request: URLRequest, statusCode: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
    }

    /// The users encoded the way the server sends them (ISO 8601 dates).
    nonisolated private static func json(_ users: [User]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(users)
    }

    // MARK: Success

    @Test func decodesUsersFromA200() async throws {
        let users = Fixture.users(3)

        let loaded = try await repository(statusCode: 200, body: Self.json(users)).loadUsers()

        #expect(loaded == users)
    }

    /// Any 2xx is success, not just 200.
    @Test func acceptsOther2xxStatuses() async throws {
        let users = Fixture.users(1)

        let loaded = try await repository(statusCode: 203, body: Self.json(users)).loadUsers()

        #expect(loaded == users)
    }

    @Test func emptyArrayIsAValidResponse() async throws {
        let loaded = try await repository(statusCode: 200, body: Data("[]".utf8)).loadUsers()

        #expect(loaded.isEmpty)
    }

    @Test func sendsAJSONGetToTheEndpoint() async throws {
        let sent = OSAllocatedUnfairLock<URLRequest?>(initialState: nil)
        let repository = repository { request in
            sent.withLock { $0 = request }
            return (Data("[]".utf8), Self.response(for: request, statusCode: 200))
        }

        _ = try await repository.loadUsers()

        let request = try #require(sent.withLock { $0 })
        #expect(request.url == URL(string: "https://stub.test/api/v1/stories.json"))
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    // MARK: Server errors

    @Test(arguments: [304, 400, 404, 429, 500, 503])
    func non2xxStatusIsAServerError(statusCode: Int) async throws {
        // Even a body that would decode doesn't count when the status says it failed.
        let body = try Self.json(Fixture.users(1))

        let error = await #expect(throws: StoryLoadError.self) {
            try await repository(statusCode: statusCode, body: body).loadUsers()
        }

        #expect(error == .server(statusCode: statusCode))
    }

    // MARK: Decoding errors

    @Test(arguments: [
        "",                          // empty body
        "not json",                  // not JSON at all
        #"{"users": []}"#,           // wrong top-level shape
        #"[{"id": "user-1"}]"#,      // missing fields
        "<html>Rate limited</html>", // an HTML error page served with 200
    ])
    func unreadableBodyIsADecodingError(body: String) async {
        let error = await #expect(throws: StoryLoadError.self) {
            try await repository(statusCode: 200, body: Data(body.utf8)).loadUsers()
        }

        #expect(error == .decoding)
    }

    // MARK: Transport errors

    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, StoryLoadError.offline),
        (.networkConnectionLost, .offline),
        (.cannotFindHost, .offline),
        (.timedOut, .timeout),
        (.badServerResponse, .server(statusCode: 0)),
        (.secureConnectionFailed, .unknown),
    ])
    func transportFailuresMapToStoryLoadError(code: URLError.Code, expected: StoryLoadError) async {
        let error = await #expect(throws: StoryLoadError.self) {
            try await repository { _ in throw URLError(code) }.loadUsers()
        }

        #expect(error == expected)
    }

    @Test func unexpectedErrorsAreUnknown() async {
        let error = await #expect(throws: StoryLoadError.self) {
            try await repository { _ in throw TestError.load }.loadUsers()
        }

        #expect(error == .unknown)
    }

    // MARK: Cancellation

    @Test func cancellationIsRethrownNotMapped() async {
        await #expect(throws: CancellationError.self) {
            try await repository { _ in throw CancellationError() }.loadUsers()
        }
    }

    /// URLSession reports a cancelled task as `URLError(.cancelled)`; that's still cancellation,
    /// not an error to show the user.
    @Test func cancelledURLRequestIsRethrownAsCancellation() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await repository { _ in throw URLError(.cancelled) }.loadUsers()
        }

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }

    // MARK: Through URLSessionHTTPClient

    private func liveClientRepository(stubbing reply: StubURLProtocol.Reply) -> RemoteStoryRepository {
        let url = StubURLProtocol.uniqueURL()
        StubURLProtocol.stub(url, with: reply)
        let client = URLSessionHTTPClient(configuration: StubURLProtocol.install(in: URLSessionHTTPClient.makeConfiguration()))
        let endpoint = StoryEndpoint(baseURL: url.deletingLastPathComponent(), path: url.lastPathComponent)
        return RemoteStoryRepository(client: client, endpoint: endpoint)
    }

    @Test func loadsThroughTheRealClient() async throws {
        let users = Fixture.users(2)
        let repository = try liveClientRepository(stubbing: .http(
            statusCode: 200,
            body: Self.json(users),
            headers: ["Content-Type": "text/plain; charset=utf-8"] // what raw.githubusercontent.com sends
        ))

        let loaded = try await repository.loadUsers()

        #expect(loaded == users)
    }

    @Test func notFoundThroughTheRealClientIsAServerError() async {
        let repository = liveClientRepository(stubbing: .http(statusCode: 404, body: Data("404: Not Found".utf8)))

        let error = await #expect(throws: StoryLoadError.self) {
            try await repository.loadUsers()
        }

        #expect(error == .server(statusCode: 404))
    }

    @Test func offlineThroughTheRealClientIsOffline() async {
        let repository = liveClientRepository(stubbing: .failure(.notConnectedToInternet))

        let error = await #expect(throws: StoryLoadError.self) {
            try await repository.loadUsers()
        }

        #expect(error == .offline)
    }
}

/// `StoryEndpoint` builds the URL the app fetches from one base URL and path.
struct StoryEndpointTests {

    @Test func joinsBaseURLAndPath() {
        let endpoint = StoryEndpoint(baseURL: URL(string: "https://example.com/api/")!, path: "v1/stories.json")

        #expect(endpoint.url == URL(string: "https://example.com/api/v1/stories.json"))
    }

    @Test func liveEndpointIsTheStoriesAPIRepo() {
        #expect(StoryEndpoint.live.url == URL(string: "https://raw.githubusercontent.com/rom4in/stories-api/main/v1/stories.json"))
    }

    @Test func requestIsAJSONGet() {
        let request = StoryEndpoint.live.request

        #expect(request.url == StoryEndpoint.live.url)
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }
}
