import Foundation

/// Where the stories JSON lives: a base URL plus a versioned path.
///
/// This is the one place the app's endpoint is configured. Breaking changes to the JSON go in
/// a new path (`v2/stories.json`) rather than changing `v1` under existing app versions.
nonisolated struct StoryEndpoint: Equatable, Sendable {
    var baseURL: URL
    var path: String

    /// The full URL the request goes to.
    var url: URL { baseURL.appending(path: path) }

    /// A GET request for the stories JSON. Caching is left to `HTTPClient`, which never caches.
    var request: URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

extension StoryEndpoint {
    /// The public `rom4in/stories-api` data repo, served by raw.githubusercontent.com.
    /// Its CDN caches for about 5 minutes, so an edit can take that long to show up.
    nonisolated static let live = StoryEndpoint(
        baseURL: URL(string: "https://raw.githubusercontent.com/rom4in/stories-api/main/")!,
        path: "v1/stories.json"
    )
}
