import SwiftUI
import Kingfisher

/// A single user's story as one self-contained screen: image, progress segments,
/// header and tap zones. Rendered as one face of the cube inside `StoryView`'s pager.
struct UserStoryView: View {
    
    let user: User
    let storyIndex: Int
    let progress: Double
    let chromeOpacity: Double
    let onTapBack: () -> Void
    let onTapForward: () -> Void
    let onDoubleTapLike: (CGPoint) -> Void
    let onClose: () -> Void
    let onImageLoaded: (String) -> Void
    let onImageFailed: (String) -> Void
    
    var body: some View {
        ZStack(alignment: .top) {
            imageView
            contrastGradient
            tapZones
            storyDetailsView
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    
    private var story: Story? {
        user.stories.indices.contains(storyIndex) ? user.stories[storyIndex] : user.stories.first
    }
    
    private var imageView: some View {
        ZStack {
            Color.backgroundSecondary
            imagePlaceholder
            KFImage.url(story?.imageURL)
                .onSuccess { _ in if let id = story?.id { onImageLoaded(id) } }
                .onFailure { _ in if let id = story?.id { onImageFailed(id) } }
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
    }
    
    private var imagePlaceholder: some View {
        ZStack {
            Image(systemName: "photo")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.backgroundPrimary)
                .shimmer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        
    }
    
    private var contrastGradient: some View {
        LinearGradient(gradient: Gradient(stops:
                                            [.init(color: .black.opacity(0.2), location: 0),
                                             .init(color: .clear, location: 0.2),
                                             .init(color: .clear, location: 0.8),
                                             .init(color: .black.opacity(0.2), location: 1)
                                            ]), startPoint: .top, endPoint: .bottom)
    }
    
    private var storyDetailsView: some View {
        VStack(spacing: .sm) {
            postsTimelineView
            HStack(spacing: .sm) {
                userAvatar
                userDetails
            }
            Spacer()
        }
        .padding(.lg)
        .opacity(chromeOpacity)
        .animation(.easeInOut(duration: 0.16), value: chromeOpacity)
    }
    
    private var userAvatar: some View {
        KFImage.url(user.avatarImageURL)
            .placeholder {
                Circle()
                    .foregroundStyle(.backgroundSecondary)
            }
            .resizable()
            .scaledToFill()
            .frame(width: 30, height: 30)
            .clipShape(Circle())
    }
    
    private var userDetails: some View {
        HStack(spacing: .sm) {
            Text(user.username)
            Image(systemName: "checkmark.seal.fill")
            if let story {
                Text(story.createdAt, style: .relative)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .font(.caption)
    }
    
    private var tapZones: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .gesture(storyTapGesture(width: geo.size.width))
        }
    }
    
    private func storyTapGesture(width: CGFloat) -> some Gesture {
        ExclusiveGesture(
            SpatialTapGesture(count: 2)
                .onEnded { value in
                    onDoubleTapLike(value.location)
                },
            SpatialTapGesture(count: 1)
                .onEnded { value in
                    if value.location.x < width / 2 {
                        onTapBack()
                    } else {
                        onTapForward()
                    }
                }
        )
    }
    
    private var postsTimelineView: some View {
        HStack(spacing: .sm) {
            ForEach(user.stories.indices, id: \.self) { index in
                ProgressView(value: progressValue(for: index), total: 1)
                    .progressViewStyle(StoryImageProgressStyle())
            }
        }
        .frame(height: 3)
    }
    
    private func progressValue(for index: Int) -> Double {
        if index < storyIndex { return 1 }
        if index > storyIndex { return 0 }
        return progress
    }
}

#Preview {
    UserStoryView(
        user: User(
            id: "preview-user",
            username: "username",
            displayName: "Username",
            avatarImageURL: URL(string: "https://picsum.photos/id/64/200/200")!,
            stories: [
                Story(
                    id: "preview-story-1",
                    imageURL: URL(string: "https://picsum.photos/id/102/1080/1920")!,
                    createdAt: .now.addingTimeInterval(-3600)
                ),
                Story(
                    id: "preview-story-2",
                    imageURL: URL(string: "https://picsum.photos/id/103/1080/1920")!,
                    createdAt: .now.addingTimeInterval(-1800)
                )
            ]
        ),
        storyIndex: 0,
        progress: 0.4,
        chromeOpacity: 1,
        onTapBack: {},
        onTapForward: {},
        onDoubleTapLike: { _ in },
        onClose: {},
        onImageLoaded: { _ in },
        onImageFailed: { _ in }
    )
    .colorScheme(.dark)
}
