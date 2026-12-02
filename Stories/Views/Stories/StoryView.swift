import Combine // `Timer.publish(...).autoconnect()` for the progress timer
import SwiftUI
import Kingfisher
import UIKit

struct StoryView: View {

    /// Height of the bottom message bar. The hero overlay subtracts this from the reader to size
    /// the card it expands into, so the open animation lands on the story image rather than the
    /// whole screen.
    static let messageBarHeight: CGFloat = 90

    @State private var viewModel: StoryViewModel
    @State private var isShowingHeartPop = false
    @State private var heartPopID = 0
    @State private var heartPopLocation: CGPoint?
    @State private var likeButtonAnimationID = 0
    @State private var holdToPauseTask: Task<Void, Never>?
    @State private var holdStartLocation: CGPoint?
    @State private var dragAxis = DragAxis.undecided

    /// Fully presented and not mid-dismiss. Gates the progress timer so a story can't
    /// auto-advance during the open animation or a dismiss drag.
    let isActive: Bool
    /// Live downward dismiss-drag distance in points (>= 0).
    let onDismissDragChanged: (CGFloat) -> Void
    /// Dismiss drag released; `commit` is true once it passed the dismiss threshold.
    let onDismissDragEnded: (Bool) -> Void
    /// The on-screen avatar + story image, reported whenever the active story changes.
    let onHeroContentChange: (StoryHeroContent) -> Void
    /// The active user in the full-screen viewer, used to keep the home rail's hero target aligned.
    let onCurrentUserIndexChange: (Int) -> Void
    /// Exact rendered size of the story image/card area, supplied by the presentation overlay.
    let storySize: CGSize?
    /// Tear-down request: the close button, or the story run being exhausted.
    let onClose: () -> Void

    private let dragDecisionThreshold: CGFloat = 12
    private let dismissCommitThreshold: CGFloat = 50

    private enum DragAxis {
        case undecided
        case horizontal
        case dismiss
    }

    @State private var prefetcher: ImagePrefetcher?

    init(
        users: [User],
        initialUserIndex: Int,
        store: StoryStateStore,
        isActive: Bool = true,
        onDismissDragChanged: @escaping (CGFloat) -> Void = { _ in },
        onDismissDragEnded: @escaping (Bool) -> Void = { _ in },
        onHeroContentChange: @escaping (StoryHeroContent) -> Void = { _ in },
        onCurrentUserIndexChange: @escaping (Int) -> Void = { _ in },
        storySize: CGSize? = nil,
        onClose: @escaping () -> Void = {}
    ) {
        self.isActive = isActive
        self.onDismissDragChanged = onDismissDragChanged
        self.onDismissDragEnded = onDismissDragEnded
        self.onHeroContentChange = onHeroContentChange
        self.onCurrentUserIndexChange = onCurrentUserIndexChange
        self.storySize = storySize
        self.onClose = onClose
        // `@State` keeps the first instance for this view's lifetime and ignores the ones built on
        // later re-inits, so the viewer keeps the seen/liked snapshot taken when it opened.
        _viewModel = State(
            initialValue: StoryViewModel(
                users: users,
                initialUserIndex: initialUserIndex,
                store: store
            )
        )
    }

    var body: some View {
        if viewModel.hasStories {
            populatedStoryView
        } else {
            emptyStoryView
        }
    }

    private var populatedStoryView: some View {
        ZStack(alignment: .top) {
            Color.backgroundPrimary
            VStack(spacing: .zero) {
                storyPager
                    .storyFrame(storySize)
                    .padding(.top, .sm)
                messageUI
            }
        }
        .colorScheme(.dark)
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: viewModel.currentStory.id) {
            viewModel.markCurrentStoryViewedIfImageLoaded()
            onHeroContentChange(
                StoryHeroContent(
                    avatarImageURL: viewModel.currentUser.avatarImageURL,
                    storyImageURL: viewModel.currentStory.imageURL
                )
            )
            onCurrentUserIndexChange(viewModel.currentUserIndex)
            prefetchUpcoming()
        }
        .onReceive(timer) { _ in
            guard isActive else { return }
            if viewModel.advanceProgress() {
                onClose()
            }
        }
        .onDisappear {
            cancelHold()
            prefetcher?.stop()
        }
    }

    private var emptyStoryView: some View {
        ZStack {
            Color.backgroundPrimary
                .ignoresSafeArea()
            Text("No stories")
                .font(.footnote)
                .foregroundStyle(.textSecondary)
        }
        .colorScheme(.dark)
    }

    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    /// One page per user, positioned from `viewModel.position`. Swiping pages between users —
    /// and programmatic user changes from auto-advance or tapping past the last story — fold as
    /// a 3D cube via `CubePage`. Advancing within a single user keeps `position` fixed on the
    /// same page, so it stays instant.
    private var storyPager: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack {
                ForEach(windowIndices, id: \.self) { index in
                    UserStoryView(
                        user: viewModel.users[index],
                        storyIndex: viewModel.displayStoryIndex(forUserAt: index),
                        progress: viewModel.displayProgress(forUserAt: index),
                        chromeOpacity: viewModel.isPaused ? 0 : 1,
                        onTapBack: { viewModel.showPreviousStory() },
                        onTapForward: { showNextStoryOrClose() },
                        onDoubleTapLike: { location in likeWithHeartPop(at: location) },
                        onClose: { onClose() },
                        onImageLoaded: { id in viewModel.markStoryImageLoaded(id) },
                        onImageFailed: { id in viewModel.markStoryImageFailed(id) }
                    )
                    .frame(width: width, height: geo.size.height)
                    .modifier(CubePage(offset: Double(index) - Double(viewModel.position), width: width))
                }
                if isShowingHeartPop {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 112, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                        .transition(.scale(scale: 0.55).combined(with: .opacity))
                        .position(heartPopLocation ?? CGPoint(x: width / 2, y: geo.size.height / 2))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: width, height: geo.size.height)
            .contentShape(.rect)
            .simultaneousGesture(unifiedDragGesture(width: width))
            // VoiceOver can't use the tap zones or swipes, so the pager is one element that
            // reads the story and offers the same moves: swipe up/down (adjustable) to change
            // story, double-tap to advance, and a two-finger scrub (escape) to close.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.currentStoryAccessibilityLabel())
            .accessibilityAddTraits(.isImage)
            .accessibilityHint("Swipe up or down to change story.")
            .accessibilityAction { showNextStoryOrClose() }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: showNextStoryOrClose()
                case .decrement: viewModel.showPreviousStory()
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Like") {
                if viewModel.like() {
                    playLikeFeedback()
                }
            }
            .accessibilityAction(named: "Close", onClose)
            .accessibilityAction(.escape, onClose)
        }
    }

    private func showNextStoryOrClose() {
        if viewModel.showNextStory() {
            onClose()
        }
    }

    /// A single drag that arbitrates every press on the pager into exactly one role: a
    /// stationary hold (pause), a horizontal swipe (page between users), or a downward
    /// swipe (interactive dismiss). Folding the old paging + hold-to-pause gestures into
    /// one removes the simultaneous double-fire that flickered the chrome on swipe-down.
    /// Attached `.simultaneousGesture` so the child tap zones keep receiving taps.
    private func unifiedDragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                updateDrag(with: value, width: width)
            }
            .onEnded { value in
                endDrag(with: value, width: width)
            }
    }

    private func updateDrag(with value: DragGesture.Value, width: CGFloat) {
        switch dragAxis {
        case .undecided:
            if holdStartLocation == nil {
                holdStartLocation = value.startLocation
                scheduleHoldToPause()
            }

            let dx = value.translation.width
            let dy = value.translation.height
            guard hypot(dx, dy) > dragDecisionThreshold else { return }

            holdToPauseTask?.cancel()
            holdToPauseTask = nil

            if dy > abs(dx) {
                dragAxis = .dismiss
                onDismissDragChanged(max(0, dy))
            } else {
                dragAxis = .horizontal
                // A real swipe started: undo any pause the hold timer applied.
                viewModel.resume()
                viewModel.dragChanged(translation: dx, width: width)
            }
        case .horizontal:
            viewModel.dragChanged(translation: value.translation.width, width: width)
        case .dismiss:
            onDismissDragChanged(max(0, value.translation.height))
        }
    }

    private func endDrag(with value: DragGesture.Value, width: CGFloat) {
        let axis = dragAxis
        dragAxis = .undecided
        holdToPauseTask?.cancel()
        holdToPauseTask = nil
        holdStartLocation = nil

        switch axis {
        case .undecided:
            // A tap or a stationary hold released: undo any pause it applied.
            viewModel.resume()
        case .horizontal:
            viewModel.dragEnded(predictedTranslation: value.predictedEndTranslation.width, width: width)
        case .dismiss:
            let commit = value.translation.height > dismissCommitThreshold
            onDismissDragEnded(commit)
            // On a snap-back the story stays open, so restore chrome a hold may have paused.
            // On commit we're leaving, so leave it be (the overlay hides StoryView anyway).
            if !commit {
                viewModel.resume()
            }
        }
    }

    private func scheduleHoldToPause() {
        holdToPauseTask?.cancel()
        holdToPauseTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            viewModel.pause()
        }
    }

    private func cancelHold() {
        holdToPauseTask?.cancel()
        holdToPauseTask = nil
        holdStartLocation = nil
        viewModel.resume()
    }

    /// Warm the next images Kingfisher will be asked for, so each advance shows an already-cached
    /// image instead of a placeholder. Cancels any in-flight prefetch first so a jump or
    /// fast-forward doesn't keep fetching an abandoned path. The ViewModel decides *which* URLs.
    private func prefetchUpcoming() {
        prefetcher?.stop()
        let urls = viewModel.upcomingImageURLs()
        guard !urls.isEmpty else { return }
        let prefetcher = ImagePrefetcher(urls: urls)
        prefetcher.start()
        self.prefetcher = prefetcher
    }

    /// Render the active user plus its immediate neighbours — the only faces a single cube turn
    /// can reveal. Crucially this is keyed on the committed `currentUserIndex`, NOT the animating
    /// `position`: every transition targets a neighbour that is already in this set, so the
    /// `ForEach` keeps a stable structure throughout the fold. Keying it on `position` instead
    /// would insert a new page into the `ForEach` on the first frame of a programmatic
    /// `withAnimation` (when `position` jumps to the integer target), and that mid-flight
    /// structural change cancels the in-progress `CubePage` interpolation — the bug that made
    /// auto-advance snap to tiny edge-on faces while a swipe (which starts mid-position, with the
    /// neighbour already present) folded cleanly. The window only grows once the fold commits.
    private var windowIndices: [Int] {
        let current = viewModel.currentUserIndex
        let lower = max(0, current - 1)
        let upper = min(viewModel.lastUserIndex, current + 1)
        guard lower <= upper else { return [] }
        return Array(lower...upper)
    }

    private var messageUI: some View {
        HStack(spacing: .xl) {
            TextField("Send message...", text: $viewModel.message)
                .textFieldStyle(.plain)
                .padding(.horizontal, .xl)
                .frame(height: 54)
                .overlay {
                    Capsule()
                        .stroke(.textPrimary.opacity(0.5), lineWidth: 1)
                }
                .submitLabel(.send)
                .disabled(true)

            Button {
                if viewModel.toggleLike() {
                    playLikeFeedback()
                }
            } label: {
                Image(systemName: viewModel.isCurrentStoryLiked ? "heart.fill" : "heart")
                    .symbolEffect(.bounce, options: .speed(2.6), value: likeButtonAnimationID)
                    .foregroundStyle(viewModel.isCurrentStoryLiked ? .red : .textPrimary)
            }
            .accessibilityLabel("Like")
            .accessibilityAddTraits(viewModel.isCurrentStoryLiked ? .isSelected : [])

            Button {
                // Sharing is a non-functional placeholder (see the README's trade-offs).
            } label: {
                Image(systemName: "paperplane")
            }
            .accessibilityLabel("Share")
        }
        .frame(height: Self.messageBarHeight)
        .foregroundStyle(.textPrimary)
        .padding(.horizontal, .lg)
        .opacity(viewModel.isPaused ? 0 : 1)
        .animation(.easeInOut(duration: 0.16), value: viewModel.isPaused)
    }

    private func likeWithHeartPop(at location: CGPoint) {
        if viewModel.like() {
            playLikeFeedback()
        }

        heartPopID += 1
        let currentHeartPopID = heartPopID
        heartPopLocation = location

        withAnimation(.spring(response: 0.11, dampingFraction: 0.52)) {
            isShowingHeartPop = true
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(430))
            guard currentHeartPopID == heartPopID else { return }

            withAnimation(.easeOut(duration: 0.16)) {
                isShowingHeartPop = false
            }
        }
    }

    private func playLikeFeedback() {
        likeButtonAnimationID += 1
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.85)
    }
}


#Preview {
    StoryView(
        users: User.previews,
        initialUserIndex: 0,
        store: .inMemory()
    )
}
