import SwiftUI

/// The two images the hero card cross-fades between: the tapped (or currently shown)
/// user's avatar and their on-screen story image. Reported up from `StoryView` so the
/// card keeps matching the live content after paging between users.
struct StoryHeroContent: Equatable {
    var avatarImageURL: URL
    var storyImageURL: URL
}

/// Records each story avatar's frame, keyed by its `InfiniteStoryItem.id`, so the
/// overlay can expand from / collapse to the exact tapped avatar.
struct AvatarFrameKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The on-screen frame (global coordinates) of the story image area, reported up from
/// `StoryView`. The hero overlay expands into this measured rect instead of a computed one, so
/// the open/close animation lands exactly on the image — no size/scale jump at hand-off.
struct StoryCardFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

extension View {
    /// Publishes this view's frame (keyed by `id`) into `AvatarFrameKey`, in global
    /// (window) coordinates so it lines up with the full-screen hero overlay.
    func reportAvatarFrame(id: Int) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: AvatarFrameKey.self,
                    value: [id: proxy.frame(in: .global)]
                )
            }
        )
    }
}

func lerp(_ from: CGFloat, _ to: CGFloat, _ t: CGFloat) -> CGFloat {
    from + (to - from) * t
}
