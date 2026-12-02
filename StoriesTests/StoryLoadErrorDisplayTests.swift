import Testing
import UIKit
@testable import Stories

/// The icon the rail's error state shows for each `StoryLoadError`.
struct StoryLoadErrorDisplayTests {

    @Test(arguments: [
        (StoryLoadError.offline, "wifi.slash"),
        (.timeout, "hourglass"),
        (.server(statusCode: 500), "exclamationmark.icloud"),
        (.server(statusCode: 0), "exclamationmark.icloud"),
        (.decoding, "exclamationmark.triangle"),
        (.unknown, "exclamationmark.triangle"),
    ])
    func systemImageMatchesError(error: StoryLoadError, expected: String) {
        #expect(error.systemImage == expected)
    }

    /// Being offline is the user's to fix, so it must not look like a server problem.
    @Test(arguments: [StoryLoadError.timeout, .server(statusCode: 500), .decoding, .unknown])
    func offlineIconDiffersFromOtherErrors(other: StoryLoadError) {
        #expect(StoryLoadError.offline.systemImage != other.systemImage)
    }

    /// A misspelled symbol name renders nothing, so check each one exists in SF Symbols.
    @Test(arguments: [
        StoryLoadError.offline,
        .timeout,
        .server(statusCode: 500),
        .decoding,
        .unknown,
    ])
    func systemImageIsARealSymbol(error: StoryLoadError) {
        #expect(UIImage(systemName: error.systemImage) != nil)
    }
}
