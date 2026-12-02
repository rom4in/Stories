import Foundation

nonisolated extension StoryLoadError {
    /// SF Symbol shown beside the message in the rail's error state, so offline reads
    /// differently from a server-side problem at a glance.
    var systemImage: String {
        switch self {
        case .offline:
            "wifi.slash"
        case .timeout:
            "hourglass"
        case .server:
            "exclamationmark.icloud"
        case .decoding, .unknown:
            "exclamationmark.triangle"
        }
    }
}
