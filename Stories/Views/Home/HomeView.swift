import SwiftUI
import SwiftData
import Kingfisher

struct ContentView: View {

    @Query private var viewedStories: [ViewedStoryRecord]
    @Query private var likedStories: [LikedStoryRecord]
    @State private var users: [User] = []
    @State private var items: [InfiniteStoryItem] = []
    @State private var isLoadingPage = false
    @State private var loadingError: String?

    // Hero transition state.
    @State private var selectedStoryItem: InfiniteStoryItem?
    @State private var avatarFrames: [Int: CGRect] = [:]
    @State private var sourceFrame: CGRect = .zero
    @State private var heroContent: StoryHeroContent?
    @State private var storyCardFrame: CGRect = .zero  // measured story-image frame (global)
    @State private var heroProgress: CGFloat = 0      // 0 = collapsed on avatar, 1 = full story
    @State private var dismissDrag: CGFloat = 0       // live downward dismiss-drag (points)
    @State private var isFullyOpen = false            // open animation finished, StoryView interactive
    @State private var isDismissing = false           // a dismiss drag / close is in flight

    private let initialPageCount = 3

    var body: some View {
        let viewedStoryIDs = Set(viewedStories.map(\.storyID))
        let likedStoryIDs = Set(likedStories.map(\.storyID))

        ZStack {
            homeContent(viewedStoryIDs: viewedStoryIDs, likedStoryIDs: likedStoryIDs)
                .allowsHitTesting(selectedStoryItem == nil)

            if selectedStoryItem != nil {
                storyPresentation(viewedStoryIDs: viewedStoryIDs, likedStoryIDs: likedStoryIDs)
                    .zIndex(1)
            }
        }
        .onPreferenceChange(AvatarFrameKey.self) { frames in
            avatarFrames = frames
        }
        .onPreferenceChange(StoryCardFrameKey.self) { frame in
            // Keep the last real frame so a close (StoryView leaving → .zero) doesn't blip.
            if frame != .zero { storyCardFrame = frame }
        }
        .task {
            await loadUsers()
        }
    }

    private func homeContent(
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) -> some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack {
                    storyListContent(
                        viewedStoryIDs: viewedStoryIDs,
                        likedStoryIDs: likedStoryIDs
                    )
                    postsView
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Image(systemName: "paperplane.fill")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Image(systemName: "bell.fill")
                    }
                    ToolbarItem(placement: .principal) {
                        Image(.appLogo)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 28)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task {
            await loadUsers()
        }
    }

    @ViewBuilder
    private func storyListContent(
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) -> some View {
        if let loadingError {
            Text(loadingError)
                .font(.footnote)
                .foregroundStyle(.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 120)
                .padding(.horizontal, .lg)
        } else if users.isEmpty {
            StoriesListPlaceHolder()
        } else {
            storiesView(
                viewedStoryIDs: viewedStoryIDs,
                likedStoryIDs: likedStoryIDs
            )
        }
    }

    private func storiesView(
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: .twoXl) {
                ForEach(items) { item in
                    Button {
                        openStory(item, viewedStoryIDs: viewedStoryIDs)
                    } label: {
                        AvatarView(
                            user: item.user,
                            isUnseen: ViewedStoryStore.hasUnviewedStory(
                                for: item.user,
                                viewedStoryIDs: viewedStoryIDs
                            )
                        )
                        .reportAvatarFrame(id: item.id)
                        .opacity(selectedStoryItem?.id == item.id ? 0 : 1)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        appendPageIfNeeded(after: item)
                    }
                }
            }
        }
        .contentMargins(.lg)
        .frame(height: 120)
    }

    // MARK: - Hero transition

    @ViewBuilder
    private func storyPresentation(
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) -> some View {
        GeometryReader { proxy in
            // No `.ignoresSafeArea()` on the reader: it respects the safe area, so `StoryView`
            // lays out below the status bar / above the home indicator natively. The dim is a
            // full-screen `.background` (below) instead of a sibling that forced full-bleed.
            let originGlobal = proxy.frame(in: .global).origin
            // Target the *measured* story-image frame (reported up from `StoryView`), converted
            // from global into this reader's local space, so the hero lands exactly on the image.
            // Until the first layout reports it, fall back to the reader minus the message bar.
            let cardRect: CGRect = storyCardFrame == .zero
                ? CGRect(x: 0, y: 0, width: proxy.size.width, height: proxy.size.height - StoryView.messageBarHeight)
                : CGRect(
                    x: storyCardFrame.minX - originGlobal.x,
                    y: storyCardFrame.minY - originGlobal.y,
                    width: storyCardFrame.width,
                    height: storyCardFrame.height
                )
            // Reshape the avatar source to the card's aspect ratio (kept centered on the avatar),
            // so the frame holds a constant aspect through the whole morph. Otherwise the frame
            // stretches from square → tall and `scaledToFill` re-crops the image every frame —
            // which reads as the picture "zooming" during the open, then snapping at hand-off.
            let avatarRect = localSource(globalOrigin: originGlobal, fullRect: cardRect)
            let source: CGRect = {
                guard cardRect.width > 0, cardRect.height > 0 else { return avatarRect }
                let h = avatarRect.width * (cardRect.height / cardRect.width)
                return CGRect(
                    x: avatarRect.minX,
                    y: avatarRect.midY - h / 2,
                    width: avatarRect.width,
                    height: h
                )
            }()
            let p = effectiveProgress
            let w = lerp(source.width, cardRect.width, p)
            let h = lerp(source.height, cardRect.height, p)
            let cx = lerp(source.midX, cardRect.midX, p)
            let cy = lerp(source.midY, cardRect.midY, p) + dismissDrag
            let corner = lerp(min(source.width, source.height) / 2, 8, p)
            let avatarOpacity = max(0, 1 - p * 1.6)
            let interactive = isFullyOpen && !isDismissing

            ZStack {
                StoryView(
                    users: users,
                    initialUserIndex: storyInitialIndex,
                    viewedStoryIDs: viewedStoryIDs,
                    likedStoryIDs: likedStoryIDs,
                    isActive: interactive,
                    onDismissDragChanged: handleDismissDrag,
                    onDismissDragEnded: handleDismissEnded,
                    onHeroContentChange: { heroContent = $0 },
                    onClose: closeStory
                )
                .opacity(interactive ? 1 : 0)
                .allowsHitTesting(isFullyOpen || isDismissing)

                heroCard(avatarOpacity: avatarOpacity)
                    .frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: corner))
                    .position(x: cx, y: cy)
                    .opacity(interactive ? 0 : 1)
                    .allowsHitTesting(false)
            }
        }
        // Scrim lives on the reader, not the inner ZStack: as a `.background` it can't resize its
        // primary, so the story content stays at the safe-area size (and the reader's
        // `proxy.size`) instead of being inflated to full-screen — which is what made the card
        // taller than the hero target and pushed the image up under the Dynamic Island.
        .background(
            Color.black
                .opacity(Double(overlayBackgroundOpacity))
                .ignoresSafeArea()
        )
    }

    @ViewBuilder
    private func heroCard(avatarOpacity: CGFloat) -> some View {
        ZStack {
            if let url = heroContent?.storyImageURL {
                // Identical chain to `UserStoryView.imageView` (resizable → scaledToFill → fill
                // frame → clipped). Without the explicit frame+clip, `scaledToFill` resolves
                // against a different proposed size and crops tighter, so the picture changed
                // scale at the hero hand-off.
                KFImage.url(url)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            if let url = heroContent?.avatarImageURL {
                KFImage.url(url)
                    .resizable()
                    .scaledToFill()
                    .opacity(Double(avatarOpacity))
            }
        }
    }

    /// The tapped avatar's frame converted from global into the overlay's local space,
    /// squared off to the ring so the card starts as a clean circle.
    private func localSource(globalOrigin: CGPoint, fullRect: CGRect) -> CGRect {
        guard sourceFrame != .zero else { return fullRect }
        return CGRect(
            x: sourceFrame.minX - globalOrigin.x,
            y: sourceFrame.minY - globalOrigin.y,
            width: sourceFrame.width,
            height: sourceFrame.height
        )
    }

    /// Progress blended with a slight shrink as the dismiss drag travels, so the card
    /// eases down toward the avatar while the finger pulls it.
    private var effectiveProgress: CGFloat {
        let dragShrink = min(dismissDrag / 400, 1) * 0.18
        return max(0, min(1, heroProgress - dragShrink))
    }

    /// Dim behind the story; lightens as the dismiss drag travels so home peeks through.
    private var overlayBackgroundOpacity: CGFloat {
        let dragFade = min(dismissDrag / 300, 1) * 0.7
        return max(0, heroProgress - dragFade)
    }

    private var storyInitialIndex: Int {
        guard let id = selectedStoryItem?.id, !users.isEmpty else { return 0 }
        return id % users.count
    }

    private func openStory(_ item: InfiniteStoryItem, viewedStoryIDs: Set<String>) {
        guard !users.isEmpty else { return }

        let raw = avatarFrames[item.id] ?? .zero
        sourceFrame = raw == .zero
            ? .zero
            : CGRect(x: raw.minX, y: raw.minY, width: raw.width, height: raw.width)

        let user = item.user
        let firstUnviewed = user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
        let storyURL = user.stories.indices.contains(firstUnviewed)
            ? user.stories[firstUnviewed].imageURL
            : user.avatarImageURL
        heroContent = StoryHeroContent(avatarImageURL: user.avatarImageURL, storyImageURL: storyURL)

        isFullyOpen = false
        isDismissing = false
        dismissDrag = 0
        heroProgress = 0
        selectedStoryItem = item

        withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
            heroProgress = 1
        } completion: {
            isFullyOpen = true
        }
    }

    private func closeStory() {
        isFullyOpen = false
        isDismissing = true
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) {
            heroProgress = 0
            dismissDrag = 0
        } completion: {
            selectedStoryItem = nil
            heroContent = nil
            sourceFrame = .zero
            isDismissing = false
            heroProgress = 0
            dismissDrag = 0
        }
    }

    private func handleDismissDrag(_ distance: CGFloat) {
        if !isDismissing {
            isDismissing = true
            isFullyOpen = false
        }
        dismissDrag = distance
    }

    private func handleDismissEnded(_ commit: Bool) {
        if commit {
            closeStory()
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                dismissDrag = 0
            } completion: {
                isDismissing = false
                isFullyOpen = true
            }
        }
    }

    private var postsView: some View {
        LazyVStack(spacing: .xl) {
            ForEach(0..<20) { _ in
                PostPlaceHolder()
            }
        }
    }

    private func loadUsers() async {
        guard users.isEmpty else { return }

        do {
            let loadedUsers = try await StoryDataSource.loadUsers()
            users = loadedUsers
            seedInitialItems(from: loadedUsers)
            loadingError = nil
        } catch {
            loadingError = error.localizedDescription
        }
    }

    private func seedInitialItems(from users: [User]) {
        items = InfiniteStoryItems.makePage(
            startIndex: 0,
            count: users.count * initialPageCount,
            from: users
        )
    }

    private func appendPageIfNeeded(after item: InfiniteStoryItem) {
        guard !users.isEmpty, !isLoadingPage else { return }
        guard item.id >= items.count - users.count else { return }

        isLoadingPage = true
        defer { isLoadingPage = false }

        items.append(
            contentsOf: InfiniteStoryItems.makePage(
                startIndex: items.count,
                count: users.count,
                from: users
            )
        )
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [ViewedStoryRecord.self, LikedStoryRecord.self], inMemory: true)
}
