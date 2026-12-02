import Foundation

/// Why loading stories failed, reduced to the cases the UI can say something useful about.
///
/// Repositories throw this type so views never have to understand `URLError` or
/// `DecodingError`. Use `StoryLoadError(error)` to map any thrown error onto a case.
nonisolated enum StoryLoadError: LocalizedError, Equatable, Sendable {
    /// No usable network path: airplane mode, Wi-Fi without internet, host unreachable.
    case offline
    /// The request started but the server didn't answer in time.
    case timeout
    /// The server answered with a non-2xx status code.
    case server(statusCode: Int)
    /// The response arrived but its body isn't the stories JSON we expect.
    case decoding
    /// Anything else.
    case unknown

    init(_ error: Error) {
        switch error {
        case let error as StoryLoadError:
            self = error
        case let error as URLError:
            self = Self.map(error.code)
        case is DecodingError:
            self = .decoding
        default:
            self = .unknown
        }
    }

    private static func map(_ code: URLError.Code) -> StoryLoadError {
        switch code {
        case .notConnectedToInternet,
             .networkConnectionLost,
             .dataNotAllowed,
             .internationalRoamingOff,
             .callIsActive,
             // A connected path without working DNS or routing (e.g. a captive portal)
             // surfaces as these; to the user it's the same as being offline.
             .cannotFindHost,
             .cannotConnectToHost,
             .dnsLookupFailed:
            .offline
        case .timedOut:
            .timeout
        case .badServerResponse:
            .server(statusCode: 0)
        case .cannotDecodeContentData,
             .cannotDecodeRawData,
             .cannotParseResponse,
             .zeroByteResource:
            .decoding
        default:
            .unknown
        }
    }

    /// Whether the network coming back is a good reason to try again without the user asking.
    ///
    /// Offline and timeout failures are about the connection, so a new network path may fix
    /// them. Server, decoding and unknown failures won't change because the network did, so
    /// retrying them automatically would only repeat the same error.
    var isRecoverableByReconnecting: Bool {
        switch self {
        case .offline, .timeout:
            true
        case .server, .decoding, .unknown:
            false
        }
    }

    /// Short, user-facing explanation of what went wrong.
    var message: String {
        switch self {
        case .offline:
            "You're offline. Check your connection and try again."
        case .timeout:
            "The server took too long to respond. Try again."
        case .server(let statusCode) where statusCode > 0:
            "The server couldn't load stories (error \(statusCode)). Try again later."
        case .server:
            "The server couldn't load stories. Try again later."
        case .decoding:
            "Stories couldn't be read. Try again later."
        case .unknown:
            "Something went wrong loading stories. Try again."
        }
    }

    var errorDescription: String? { message }
}
