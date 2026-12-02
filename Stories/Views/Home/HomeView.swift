import SwiftUI
import Kingfisher

struct HomeView: View {

    @Environment(StoryStateStore.self) private var store
    @State private var viewModel: HomeViewModel

    // Hero transition state.
    @State private var avatarFrames: [Int: CGRect] = [:]
    @State private var sourceFrame: CGRect = .zero
    @State private var storyRailScrollTargetID: Int?
    @State private var heroProgress: CGFloat = 0      // 0 = collapsed on avatar, 1 = full story
    @State private var dismissDrag: CGFloat = 0       // live downward dismiss-drag (points)
    @State private var isFullyOpen = false            // open animation finished, StoryView interactive
    @State private var isDismissing = false           // a dismiss drag / close is in flight

    init(
        loadStories: LoadStoriesUseCase = .live,
        connectivity: any ConnectivityMonitor = .live
    ) {
        _viewModel = State(initialValue: HomeViewModel(
            loadStories: loadStories,
            connectivity: connectivity
        ))
    }

    var body: some View {
        // Reading the set here registers the body with Observation, so the rail's seen rings
        // refresh live as the open viewer marks stories viewed.
        let viewedStoryIDs = store.viewedStoryIDs

        GeometryReader { proxy in
            let screenSize = proxy.size
            let rootGlobalOrigin = proxy.frame(in: .global).origin

            ZStack {
                Color.backgroundPrimary

                homeContent(viewedStoryIDs: viewedStoryIDs)
                    .allowsHitTesting(viewModel.selectedStoryItem == nil)

                if viewModel.selectedStoryItem != nil {
                    storyPresentation(
                        screenSize: screenSize,
                        rootGlobalOrigin: rootGlobalOrigin
                    )
                    .zIndex(1)
                }
            }
        }
        .onPreferenceChange(AvatarFrameKey.self) { frames in
            avatarFrames = frames
            syncSourceFrameWithSelectedItem()
        }
        .task {
            await viewModel.loadUsers()
        }
        .task {
            await viewModel.observeConnectivity()
        }
    }

    private func homeContent(viewedStoryIDs: Set<String>) -> some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack {
                    storyListContent(viewedStoryIDs: viewedStoryIDs)
                    postsView
                }
                .toolbar {
                    // Decorative placeholders, not buttons, so VoiceOver skips them.
                    ToolbarItem(placement: .topBarTrailing) {
                        Image(systemName: "paperplane.fill")
                            .accessibilityHidden(true)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Image(systemName: "bell.fill")
                            .accessibilityHidden(true)
                    }
                    ToolbarItem(placement: .principal) {
                        Image(.appLogo)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 28)
                            .accessibilityLabel("Stories")
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
            }
            // Pull to refresh retries a failed load, so the feed can recover once the connection
            // is back. Once stories are loaded `retry()` does nothing and the spinner just ends.
            .refreshable {
                await viewModel.retry()
            }
        }
    }

    @ViewBuilder
    private func storyListContent(viewedStoryIDs: Set<String>) -> some View {
        switch viewModel.loadState {
        case .idle, .loading:
            StoriesListPlaceHolder()
        case .loaded:
            storiesView(viewedStoryIDs: viewedStoryIDs)
        case .failed(let error):
            StoriesListErrorView(error: error) {
                Task { await viewModel.retry() }
            }
        }
    }

    private func storiesView(viewedStoryIDs: Set<String>) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: .twoXl) {
                    ForEach(viewModel.items) { item in
                        Button {
                            openStory(item, viewedStoryIDs: viewedStoryIDs)
                        } label: {
                            AvatarView(
                                user: item.user,
                                isUnseen: store.hasUnviewedStory(for: item.user)
                            )
                            .reportAvatarFrame(id: item.id)
                            .opacity(viewModel.selectedStoryItem?.id == item.id ? 0 : 1)
                        }
                        .id(item.id)
                        .buttonStyle(.plain)
                        .onAppear {
                            viewModel.appendPageIfNeeded(after: item)
                        }
                    }
                }
            }
            .contentMargins(.lg)
            .onChange(of: storyRailScrollTargetID) { _, itemID in
                guard let itemID else { return }
                withAnimation(.easeInOut(duration: 0.18)) {
                    proxy.scrollTo(itemID, anchor: .center)
                }
            }
        }
        .frame(height: 120)
    }

    // MARK: - Hero transition

    @ViewBuilder
    private func storyPresentation(
        screenSize: CGSize,
        rootGlobalOrigin: CGPoint
    ) -> some View {
        let targetRect = CGRect(
            x: 0,
            y: .sm,
            width: screenSize.width,
            height: screenSize.height - .sm - StoryView.messageBarHeight
        )
        let avatarRect = localSource(globalOrigin: rootGlobalOrigin, fullRect: targetRect)
        let source: CGRect = {
            guard targetRect.width > 0, targetRect.height > 0 else { return avatarRect }
            let height = avatarRect.width * (targetRect.height / targetRect.width)
            return CGRect(
                x: avatarRect.minX,
                y: avatarRect.midY - height / 2,
                width: avatarRect.width,
                height: height
            )
        }()
        let p = effectiveProgress
        let w = lerp(source.width, targetRect.width, p)
        let h = lerp(source.height, targetRect.height, p)
        let cx = lerp(source.midX, targetRect.midX, p)
        let cy = lerp(source.midY, targetRect.midY, p) + dismissDrag
        let corner = lerp(min(source.width, source.height) / 2, 8, p)
        let avatarOpacity = max(0, 1 - p * 1.6)
        let interactive = isFullyOpen && !isDismissing

        ZStack {
            StoryView(
                users: viewModel.users,
                initialUserIndex: viewModel.storyInitialIndex(),
                store: store,
                isActive: interactive,
                onDismissDragChanged: handleDismissDrag,
                onDismissDragEnded: handleDismissEnded,
                onHeroContentChange: { viewModel.heroContent = $0 },
                onCurrentUserIndexChange: focusStoryRail,
                storySize: targetRect.size,
                onClose: closeStory
            )
            .opacity(interactive ? 1 : 0)
            .allowsHitTesting(isFullyOpen || isDismissing)

            heroCard(avatarOpacity: avatarOpacity, imageSize: targetRect.size)
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: corner))
                .position(x: cx, y: cy)
                .opacity(interactive ? 0 : 1)
                .allowsHitTesting(false)
        }
        .frame(width: screenSize.width, height: screenSize.height)
        .background(
            Color.black
                .opacity(Double(overlayBackgroundOpacity))
                .ignoresSafeArea()
        )
    }

    @ViewBuilder
    private func heroCard(avatarOpacity: CGFloat, imageSize: CGSize) -> some View {
        ZStack {
            Color.black
            if let url = viewModel.heroContent?.storyImageURL {
                KFImage.url(url)
                    .resizable()
                    .scaledToFill()
                    .frame(width: imageSize.width, height: imageSize.height)
                    .clipped()
            }
            if let url = viewModel.heroContent?.avatarImageURL {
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

    private func openStory(_ item: InfiniteStoryItem, viewedStoryIDs: Set<String>) {
        guard !viewModel.users.isEmpty else { return }

        sourceFrame = avatarSourceFrame(for: item.id)

        isFullyOpen = false
        isDismissing = false
        dismissDrag = 0
        heroProgress = 0
        storyRailScrollTargetID = item.id
        viewModel.openStory(item, viewedStoryIDs: viewedStoryIDs)

        withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
            heroProgress = 1
        } completion: {
            isFullyOpen = true
        }
    }

    private func closeStory() {
        isFullyOpen = false
        isDismissing = true
        withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
            heroProgress = 0
            dismissDrag = 0
        } completion: {
            viewModel.resetSelection()
            sourceFrame = .zero
            isDismissing = false
            heroProgress = 0
            dismissDrag = 0
        }
    }

    private func focusStoryRail(on userIndex: Int) {
        guard let item = viewModel.retargetSelection(toCurrentUserIndex: userIndex) else { return }

        storyRailScrollTargetID = item.id
        syncSourceFrameWithSelectedItem()
    }

    private func syncSourceFrameWithSelectedItem() {
        guard let itemID = viewModel.selectedStoryItem?.id else { return }
        let frame = avatarSourceFrame(for: itemID)
        if frame != .zero {
            sourceFrame = frame
        }
    }

    private func avatarSourceFrame(for itemID: Int) -> CGRect {
        let raw = avatarFrames[itemID] ?? .zero
        guard raw != .zero else { return .zero }
        return CGRect(x: raw.minX, y: raw.minY, width: raw.width, height: raw.width)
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
            withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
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
        // Grey skeleton posts with no content; nothing for VoiceOver to read.
        .accessibilityHidden(true)
    }
}

#Preview("Loaded") {
    HomeView(loadStories: .preview)
        .environment(StoryStateStore.inMemory())
}

#Preview("Loading") {
    HomeView(loadStories: LoadStoriesUseCase {
        try await Task.sleep(for: .seconds(3600))
        return []
    })
    .environment(StoryStateStore.inMemory())
}

#Preview("Offline") {
    HomeView(loadStories: LoadStoriesUseCase { throw StoryLoadError.offline })
        .environment(StoryStateStore.inMemory())
}

#Preview("Server error") {
    HomeView(loadStories: LoadStoriesUseCase { throw StoryLoadError.server(statusCode: 500) })
        .environment(StoryStateStore.inMemory())
}
