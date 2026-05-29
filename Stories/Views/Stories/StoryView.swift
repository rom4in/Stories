import Combine
import SwiftUI
import SwiftData
import Kingfisher
import UIKit

struct StoryView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @StateObject private var viewModel: StoryViewModel
    @State private var isShowingHeartPop = false
    @State private var heartPopID = 0
    @State private var heartPopLocation: CGPoint?
    @State private var likeButtonAnimationID = 0
    @State private var holdToPauseTask: Task<Void, Never>?
    @State private var holdStartLocation: CGPoint?
    @State private var prefetcher: ImagePrefetcher?

    init(
        users: [User],
        initialUserIndex: Int,
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) {
        _viewModel = StateObject(
            wrappedValue: StoryViewModel(
                users: users,
                initialUserIndex: initialUserIndex,
                viewedStoryIDs: viewedStoryIDs,
                likedStoryIDs: likedStoryIDs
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
                .ignoresSafeArea()
            VStack(spacing: .zero) {
                storyPager
                messageUI
            }
        }
        .colorScheme(.dark)
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: viewModel.currentStory.id) {
            prefetchUpcoming()
        }
        .onReceive(timer) { _ in
            if viewModel.advanceProgress() {
                dismiss()
            }
        }
        .onDisappear {
            cancelHoldToPause()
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
                        onTapForward: {
                            if viewModel.showNextStory() {
                                dismiss()
                            }
                        },
                        onDoubleTapLike: { location in likeWithHeartPop(at: location) },
                        onClose: { dismiss() },
                        onImageLoaded: { id in viewModel.markStoryImageLoaded(id, in: modelContext) },
                        onImageFailed: { id in viewModel.markStoryImageFailed(id) }
                    )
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
                }
            }
            .frame(width: width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        viewModel.dragChanged(translation: value.translation.width, width: width)
                    }
                    .onEnded { value in
                        viewModel.dragEnded(predictedTranslation: value.predictedEndTranslation.width, width: width)
                    }
            )
            .simultaneousGesture(holdToPauseGesture)
        }
    }

    private var holdToPauseGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                updateHoldToPause(with: value)
            }
            .onEnded { _ in
                cancelHoldToPause()
            }
    }

    private func updateHoldToPause(with value: DragGesture.Value) {
        if holdStartLocation == nil {
            holdStartLocation = value.startLocation
            holdToPauseTask?.cancel()
            holdToPauseTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
                viewModel.pause()
            }
        }

        guard let holdStartLocation else { return }
        let horizontalDistance = value.location.x - holdStartLocation.x
        let verticalDistance = value.location.y - holdStartLocation.y
        let travelDistance = sqrt(horizontalDistance * horizontalDistance + verticalDistance * verticalDistance)

        if travelDistance > 12 {
            cancelHoldToPause()
        }
    }

    private func cancelHoldToPause() {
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
                if viewModel.toggleLike(in: modelContext) {
                    playLikeFeedback()
                }
            } label: {
                Image(systemName: viewModel.isCurrentStoryLiked ? "heart.fill" : "heart")
                    .symbolEffect(.bounce, options: .speed(2.6), value: likeButtonAnimationID)
                    .foregroundStyle(viewModel.isCurrentStoryLiked ? .red : .textPrimary)
            }

            Button {
                // Sharing is a visual placeholder for the assignment UI.
            } label: {
                Image(systemName: "paperplane")
            }
        }
        .frame(height: 90)
        .foregroundStyle(.textPrimary)
        .padding(.horizontal, .lg)
        .opacity(viewModel.isPaused ? 0 : 1)
        .animation(.easeInOut(duration: 0.16), value: viewModel.isPaused)
    }

    private func likeWithHeartPop(at location: CGPoint) {
        if viewModel.like(in: modelContext) {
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
        users: [
            User(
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
            )
        ],
        initialUserIndex: 0,
        viewedStoryIDs: [],
        likedStoryIDs: []
    )
    .modelContainer(for: [ViewedStoryRecord.self, LikedStoryRecord.self], inMemory: true)
}
