import Combine
import Foundation
import SwiftData
import SwiftUI

@MainActor
final class StoryViewModel: ObservableObject {

    let users: [User]
    let storyDuration = 5.0

    /// Animation used whenever the active user changes, driving the 3D cube transition.
    static let cubeTransition: Animation = .easeInOut(duration: 0.4)

    @Published var message = ""
    @Published private(set) var currentUserIndex: Int
    @Published private(set) var currentStoryIndex: Int
    @Published private(set) var progress = 0.0
    @Published private(set) var viewedStoryIDs: Set<String>
    @Published private(set) var likedStoryIDs: Set<String>

    /// Fractional page position the pager renders from. Equals `currentUserIndex` at rest and
    /// interpolates between users during a swipe or programmatic cube transition.
    @Published private(set) var position: CGFloat

    /// A programmatic fold is in flight; pauses the progress timer so it cannot re-trigger.
    @Published private(set) var isTransitioning = false

    /// The user is dragging the pager; pauses the progress timer until the gesture ends.
    @Published private(set) var isDragging = false

    /// The user is holding the story; pauses the progress timer until touch release.
    @Published private(set) var isPaused = false

    init(
        users: [User],
        initialUserIndex: Int,
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) {
        self.users = users
        self.viewedStoryIDs = viewedStoryIDs
        self.likedStoryIDs = likedStoryIDs

        let boundedUserIndex = users.indices.contains(initialUserIndex) ? initialUserIndex : 0
        let initialStoryIndex = users.indices.contains(boundedUserIndex)
            ? Self.firstUnviewedStoryIndex(in: users[boundedUserIndex], viewedStoryIDs: viewedStoryIDs)
            : 0

        currentUserIndex = boundedUserIndex
        currentStoryIndex = initialStoryIndex
        position = CGFloat(boundedUserIndex)
    }

    var lastUserIndex: Int { users.count - 1 }

    var hasStories: Bool {
        users.indices.contains(currentUserIndex) && !users[currentUserIndex].stories.isEmpty
    }

    var currentUser: User {
        users[currentUserIndex]
    }

    var currentStory: Story {
        currentUser.stories[currentStoryIndex]
    }

    var isCurrentStoryLiked: Bool {
        likedStoryIDs.contains(currentStory.id)
    }

    /// Story to render for any page in the pager: the live story for the active user,
    /// otherwise that user's first unviewed story so neighbouring cube faces look correct.
    func displayStoryIndex(forUserAt index: Int) -> Int {
        guard users.indices.contains(index) else { return 0 }
        if index == currentUserIndex { return currentStoryIndex }
        return Self.firstUnviewedStoryIndex(in: users[index], viewedStoryIDs: viewedStoryIDs)
    }

    /// Only the active user's story animates its progress; neighbouring faces stay idle.
    func displayProgress(forUserAt index: Int) -> Double {
        index == currentUserIndex ? progress : 0
    }

    func markCurrentStoryViewed(in modelContext: ModelContext) {
        guard hasStories else { return }

        progress = 0
        viewedStoryIDs.insert(currentStory.id)
        ViewedStoryStore.markViewed(currentStory, in: modelContext)
    }

    @discardableResult
    func toggleLike(in modelContext: ModelContext) -> Bool {
        guard hasStories else { return false }

        let shouldLike = !isCurrentStoryLiked
        setCurrentStoryLiked(shouldLike, in: modelContext)
        return shouldLike
    }

    @discardableResult
    func like(in modelContext: ModelContext) -> Bool {
        guard hasStories, !isCurrentStoryLiked else { return false }

        setCurrentStoryLiked(true, in: modelContext)
        return true
    }

    /// Driven by the progress timer. Returns `true` when nothing is left to show and the
    /// viewer should dismiss. No-ops while a transition, drag, or hold is in progress.
    func advanceProgress() -> Bool {
        guard hasStories, !isTransitioning, !isDragging, !isPaused else { return false }

        let step = 0.05 / storyDuration
        let nextProgress = progress + step

        if nextProgress >= 1 {
            return showNextStory()
        } else {
            progress = nextProgress
            return false
        }
    }

    func showPreviousStory() {
        if currentStoryIndex > 0 {
            currentStoryIndex -= 1
            progress = 0
        } else if let previousUserIndex = adjacentUserIndex(offset: -1) {
            transition(to: previousUserIndex)
        } else {
            progress = 0
        }
    }

    /// Returns `true` when there is nothing left to show and the viewer should dismiss.
    func showNextStory() -> Bool {
        if currentStoryIndex < currentUser.stories.count - 1 {
            currentStoryIndex += 1
            progress = 0
            return false
        } else if let nextUserIndex = adjacentUserIndex(offset: 1) {
            transition(to: nextUserIndex)
            return false
        } else {
            return true
        }
    }

    // MARK: - Interactive paging

    func pause() {
        isPaused = true
    }

    func resume() {
        isPaused = false
    }

    /// Live finger tracking. Dragging left (negative translation) moves the position toward
    /// the next user; dragging right moves toward the previous one.
    func dragChanged(translation: CGFloat, width: CGFloat) {
        guard !isTransitioning, width > 0 else { return }
        isDragging = true
        let raw = CGFloat(currentUserIndex) - translation / width
        position = min(max(raw, 0), CGFloat(lastUserIndex))
    }

    /// End of a drag. Uses the projected (velocity-aware) end position so a flick or a drag
    /// past the halfway point commits to the neighbour; otherwise it settles back.
    func dragEnded(predictedTranslation: CGFloat, width: CGFloat) {
        isDragging = false
        guard !isTransitioning, width > 0 else { return }

        let predicted = CGFloat(currentUserIndex) - predictedTranslation / width
        let stepped = min(max(Int(predicted.rounded()), currentUserIndex - 1), currentUserIndex + 1)
        let target = min(max(stepped, 0), lastUserIndex)

        if target == currentUserIndex {
            withAnimation(Self.cubeTransition) { position = CGFloat(currentUserIndex) }
        } else {
            animateUserChange(to: target)
        }
    }

    // MARK: - Private

    /// Programmatic cube transition (auto-advance or tapping past the last story).
    private func transition(to index: Int) {
        animateUserChange(to: index)
    }

    private func animateUserChange(to index: Int) {
        guard !isTransitioning else { return }
        isTransitioning = true
        withAnimation(Self.cubeTransition) {
            position = CGFloat(index)
        } completion: { [weak self] in
            self?.commitUser(index)
            self?.isTransitioning = false
        }
    }

    /// Becomes the active user once the fold settles, so the outgoing face keeps showing its
    /// own last story throughout the animation and the progress timer resumes cleanly.
    private func commitUser(_ index: Int) {
        currentStoryIndex = Self.firstUnviewedStoryIndex(in: users[index], viewedStoryIDs: viewedStoryIDs)
        progress = 0
        currentUserIndex = index
        position = CGFloat(index)
    }

    private func adjacentUserIndex(offset: Int) -> Int? {
        let candidate = currentUserIndex + offset
        guard users.indices.contains(candidate), !users[candidate].stories.isEmpty else { return nil }
        return candidate
    }

    private func setCurrentStoryLiked(_ liked: Bool, in modelContext: ModelContext) {
        if liked {
            likedStoryIDs.insert(currentStory.id)
        } else {
            likedStoryIDs.remove(currentStory.id)
        }

        LikedStoryStore.setLiked(currentStory, liked: liked, in: modelContext)
    }

    private static func firstUnviewedStoryIndex(in user: User, viewedStoryIDs: Set<String>) -> Int {
        user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
    }
}
