import Foundation
import os

/// A `URLProtocol` that answers requests from in-memory stubs, so `URLSession`-based code
/// runs for real without touching the network.
///
/// Stubs are keyed by URL, so suites can run in parallel as long as each test uses its own
/// URL (`StubURLProtocol.uniqueURL()`). A request with no stub fails with
/// `URLError.unsupportedURL` rather than going out to the network.
nonisolated final class StubURLProtocol: URLProtocol {
    /// What a stub answers with.
    enum Reply: Sendable {
        case http(statusCode: Int, body: Data = Data(), headers: [String: String] = [:])
        /// A non-HTTP `URLResponse`, as a `file:` or custom-scheme load would produce.
        case nonHTTP(body: Data = Data())
        case failure(URLError.Code)
    }

    private struct Entry {
        var reply: Reply
        var requests: [URLRequest] = []
    }

    private static let entries = OSAllocatedUnfairLock<[URL: Entry]>(uncheckedState: [:])

    /// A URL no other test uses, on a reserved `.test` host so it can never resolve.
    static func uniqueURL() -> URL {
        URL(string: "https://stub.test/\(UUID().uuidString)/stories.json")!
    }

    /// Sets (or replaces) what `url` answers with. Replacing keeps the request log.
    static func stub(_ url: URL, with reply: Reply) {
        entries.withLock { $0[url, default: Entry(reply: reply)].reply = reply }
    }

    /// Every request that reached the stub for `url`, in order, as `URLSession` sent it.
    static func requests(for url: URL) -> [URLRequest] {
        entries.withLock { $0[url]?.requests ?? [] }
    }

    /// A configuration whose only protocol is this stub, so nothing can leak to the network.
    static func install(in configuration: URLSessionConfiguration) -> URLSessionConfiguration {
        configuration.protocolClasses = [StubURLProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = request
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let reply = Self.entries.withLock { entries -> Reply? in
            entries[url]?.requests.append(request)
            return entries[url]?.reply
        }

        switch reply {
        case let .http(statusCode, body, headers):
            let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case let .nonHTTP(body):
            let response = URLResponse(url: url, mimeType: "application/json", expectedContentLength: body.count, textEncodingName: nil)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case nil:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
        }
    }

    override func stopLoading() {}
}
