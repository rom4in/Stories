import SwiftUI

/// Shown in place of the story rail when loading fails: an icon for the kind of failure,
/// the error's message, and a button to try again.
struct StoriesListErrorView: View {

    let error: StoryLoadError
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: .lg) {
            icon
            VStack(alignment: .leading, spacing: .sm) {
                Text(error.message)
                    .font(.footnote)
                    .foregroundStyle(.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Retry", systemImage: "arrow.clockwise", action: onRetry)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(.textPrimary)
            }
        }
        .padding(.horizontal, .lg)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
    }

    private var icon: some View {
        ZStack {
            Circle()
                .foregroundStyle(.backgroundSecondary)
            Image(systemName: error.systemImage)
                .font(.title2)
                .foregroundStyle(.textSecondary)
        }
        .frame(width: 80, height: 80)
        .accessibilityHidden(true)
    }
}

#Preview("Offline") {
    StoriesListErrorView(error: .offline, onRetry: {})
}

#Preview("Timeout") {
    StoriesListErrorView(error: .timeout, onRetry: {})
}

#Preview("Server error") {
    StoriesListErrorView(error: .server(statusCode: 503), onRetry: {})
}

#Preview("Decoding") {
    StoriesListErrorView(error: .decoding, onRetry: {})
}

#Preview("Unknown") {
    StoriesListErrorView(error: .unknown, onRetry: {})
}
