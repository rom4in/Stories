import Foundation

/// Sends a request and hands back the raw body and HTTP response.
///
/// It doesn't judge the status code: a 404 or 500 comes back as a normal response so the
/// caller (e.g. a repository) decides what counts as success. It throws only for transport
/// failures (`URLError`) and for responses that aren't HTTP.
nonisolated protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// `HTTPClient` backed by an ephemeral `URLSession` that never caches.
///
/// Stories are meant to behave like live posts from a server, so nothing is stored or reused
/// in the app: no `URLCache`, no cookies or credentials on disk, and every request reloads.
/// The host's own CDN may still serve a slightly stale copy; that's outside the app's control.
nonisolated struct URLSessionHTTPClient: HTTPClient {
    /// How long a request may wait for data before failing with `URLError.timedOut`.
    static let defaultTimeout: TimeInterval = 15

    private let session: URLSession

    init(configuration: URLSessionConfiguration = Self.makeConfiguration()) {
        session = URLSession(configuration: configuration)
    }

    /// The no-cache session configuration the live client uses. Tests start from this and
    /// add a stub `URLProtocol`, so they exercise the same settings as the app.
    static func makeConfiguration(timeout: TimeInterval = defaultTimeout) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = timeout
        // Fail straight away when offline instead of waiting for a connection, so the UI
        // can show the offline state and offer a retry.
        configuration.waitsForConnectivity = false
        return configuration
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        // A request's own cache policy wins over the session's, so force it here too.
        var request = request
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            // Maps to `StoryLoadError.server(statusCode: 0)`.
            throw URLError(.badServerResponse)
        }
        return (data, httpResponse)
    }
}

extension HTTPClient where Self == URLSessionHTTPClient {
    /// The real client, so call sites can default to `client: .live`.
    nonisolated static var live: URLSessionHTTPClient { URLSessionHTTPClient() }
}
