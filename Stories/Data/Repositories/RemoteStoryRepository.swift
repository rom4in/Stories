import Foundation

/// Loads users and their stories from the server.
///
/// Fetches `endpoint` through `client`, treats any non-2xx status as a server error, and
/// decodes the body as a JSON array of users. Every failure is thrown as a
/// `StoryLoadError`, so callers never see `URLError` or `DecodingError`. The one exception is
/// cancellation, which is rethrown as `CancellationError` so callers can ignore it instead of
/// showing an error for a load nobody is waiting on.
nonisolated struct RemoteStoryRepository: StoryRepository {
    private let client: any HTTPClient
    private let endpoint: StoryEndpoint

    init(client: any HTTPClient = .live, endpoint: StoryEndpoint = .live) {
        self.client = client
        self.endpoint = endpoint
    }

    func loadUsers() async throws -> [User] {
        do {
            let (data, response) = try await client.data(for: endpoint.request)
            guard (200..<300).contains(response.statusCode) else {
                throw StoryLoadError.server(statusCode: response.statusCode)
            }
            return try await Self.decode(data)
        } catch {
            // URLSession reports a cancelled task as `URLError(.cancelled)`.
            if error is CancellationError || Task.isCancelled {
                throw CancellationError()
            }
            throw StoryLoadError(error)
        }
    }

    /// Decodes on the global executor so a large payload never blocks the main actor.
    @concurrent
    private static func decode(_ data: Data) async throws -> [User] {
        try decodeUsers(from: data)
    }

    /// Decodes the stories JSON: an array of users with ISO 8601 dates.
    static func decodeUsers(from data: Data) throws -> [User] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([User].self, from: data)
    }
}
