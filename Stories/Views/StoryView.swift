import Combine
import SwiftUI
import SwiftData
import Kingfisher

struct StoryView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @StateObject private var viewModel: StoryViewModel

    init(users: [User], initialUserIndex: Int, viewedStoryIDs: Set<String>) {
        _viewModel = StateObject(
            wrappedValue: StoryViewModel(
                users: users,
                initialUserIndex: initialUserIndex,
                viewedStoryIDs: viewedStoryIDs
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
            viewModel.markCurrentStoryViewed(in: modelContext)
        }
        .onReceive(timer) { _ in
            if viewModel.advanceProgress() {
                dismiss()
            }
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
                        onTapBack: { viewModel.showPreviousStory() },
                        onTapForward: {
                            if viewModel.showNextStory() {
                                dismiss()
                            }
                        },
                        onClose: { dismiss() }
                    )
                    .modifier(CubePage(offset: Double(index) - Double(viewModel.position), width: width))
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
        }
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
                // Likes are intentionally out of scope for this iteration.
            } label: {
                Image(systemName: "heart")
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
                        imageURL: URL(string: "https://picsum.photos/id/102/900/1600")!,
                        createdAt: .now.addingTimeInterval(-3600)
                    ),
                    Story(
                        id: "preview-story-2",
                        imageURL: URL(string: "https://picsum.photos/id/103/900/1600")!,
                        createdAt: .now.addingTimeInterval(-1800)
                    )
                ]
            )
        ],
        initialUserIndex: 0,
        viewedStoryIDs: []
    )
    .modelContainer(for: ViewedStoryRecord.self, inMemory: true)
}
