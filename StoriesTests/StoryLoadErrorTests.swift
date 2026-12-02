import Foundation
import Testing
@testable import Stories

/// The mapping from thrown errors to `StoryLoadError`, which decides which error state the
/// user sees, plus the messages that state shows.
struct StoryLoadErrorTests {

    // MARK: URLError mapping

    @Test(arguments: [
        URLError.Code.notConnectedToInternet,
        .networkConnectionLost,
        .dataNotAllowed,
        .internationalRoamingOff,
        .callIsActive,
        .cannotFindHost,
        .cannotConnectToHost,
        .dnsLookupFailed,
    ])
    func connectivityFailuresMapToOffline(code: URLError.Code) {
        #expect(StoryLoadError(URLError(code)) == .offline)
    }

    @Test func timedOutMapsToTimeout() {
        #expect(StoryLoadError(URLError(.timedOut)) == .timeout)
    }

    @Test func badServerResponseMapsToServerWithoutStatus() {
        #expect(StoryLoadError(URLError(.badServerResponse)) == .server(statusCode: 0))
    }

    @Test(arguments: [
        URLError.Code.cannotDecodeContentData,
        .cannotDecodeRawData,
        .cannotParseResponse,
        .zeroByteResource,
    ])
    func unreadableResponsesMapToDecoding(code: URLError.Code) {
        #expect(StoryLoadError(URLError(code)) == .decoding)
    }

    @Test(arguments: [
        URLError.Code.cancelled,
        .badURL,
        .unsupportedURL,
        .secureConnectionFailed,
        .unknown,
    ])
    func otherURLErrorsMapToUnknown(code: URLError.Code) {
        #expect(StoryLoadError(URLError(code)) == .unknown)
    }

    // MARK: Other errors

    @Test func decodingErrorMapsToDecoding() {
        let error = #expect(throws: DecodingError.self) {
            try RemoteStoryRepository.decodeUsers(from: Data("not json".utf8))
        }
        #expect(StoryLoadError(error!) == .decoding)
    }

    @Test func wrongShapeJSONMapsToDecoding() {
        let error = #expect(throws: DecodingError.self) {
            try RemoteStoryRepository.decodeUsers(from: Data(#"{"users": []}"#.utf8))
        }
        #expect(StoryLoadError(error!) == .decoding)
    }

    @Test(arguments: [
        StoryLoadError.offline,
        .timeout,
        .server(statusCode: 503),
        .decoding,
        .unknown,
    ])
    func storyLoadErrorPassesThroughUnchanged(error: StoryLoadError) {
        #expect(StoryLoadError(error) == error)
    }

    @Test func unrelatedErrorMapsToUnknown() {
        #expect(StoryLoadError(TestError.load) == .unknown)
    }

    // MARK: Messages

    @Test func serverMessageIncludesStatusCodeWhenKnown() {
        #expect(StoryLoadError.server(statusCode: 404).message.contains("404"))
        #expect(!StoryLoadError.server(statusCode: 0).message.contains("0)"))
    }

    @Test func offlineMessageMentionsConnection() {
        #expect(StoryLoadError.offline.message.contains("offline"))
    }

    @Test(arguments: [
        StoryLoadError.offline,
        .timeout,
        .server(statusCode: 500),
        .server(statusCode: 0),
        .decoding,
        .unknown,
    ])
    func localizedDescriptionMatchesMessage(error: StoryLoadError) {
        #expect(!error.message.isEmpty)
        #expect(error.localizedDescription == error.message)
    }

    // MARK: Reconnecting

    @Test(arguments: [StoryLoadError.offline, .timeout])
    func connectionFailuresAreRecoverableByReconnecting(error: StoryLoadError) {
        #expect(error.isRecoverableByReconnecting)
    }

    @Test(arguments: [StoryLoadError.server(statusCode: 500), .server(statusCode: 0), .decoding, .unknown])
    func otherFailuresAreNotRecoverableByReconnecting(error: StoryLoadError) {
        #expect(!error.isRecoverableByReconnecting)
    }
}
