import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class StoryViewModel {

    let users: [User]
    let storyDuration = 5.0

    /// Animation used whenever the active user changes, driving the 3D cube transition.
    static let cubeTransition: Animation = .easeInOut(duration: 0.4)

    var message = ""
    private(set) var currentUserIndex: Int
    private(set) var currentStoryIndex: Int
    private(set) var progress = 0.0
    private(set) var viewedStoryIDs: Set<String>
    private(set) var likedStoryIDs: Set<String>
    @ObservationIgnored private let store: StoryStateStore

    /// Stories whose image has loaded this session (from cache or network); together with
    /// `failedStoryIDs` this gates the progress timer so a story can't tick by while still loading.
    /// Only the timer reads it, so it stays out of observation and never re-renders the viewer.
    @ObservationIgnored private var loadedStoryIDs: Set<String> = []

    /// Stories whose image failed to load; releases the progress-timer gate so the viewer isn't
    /// stuck on an image that will never arrive.
    @ObservationIgnored private var failedStoryIDs: Set<String> = []

    /// Fractional page position the pager renders from. Equals `currentUserIndex` at rest and
    /// interpolates between users during a swipe or programmatic cube transition.
    private(set) var position: CGFloat

    /// A programmatic fold is in flight; pauses the progress timer so it cannot re-trigger.
    private(set) var isTransitioning = false

    /// The user is dragging the pager; pauses the progress timer until the gesture ends.
    private(set) var isDragging = false

    /// The user is holding the story; pauses the progress timer until touch release.
    private(set) var isPaused = false

    init(
        users: [User],
        initialUserIndex: Int,
        store: StoryStateStore? = nil
    ) {
        // `.inMemory()` is main-actor-isolated, so it can't be a default argument (those evaluate
        // in a nonisolated context); resolve it here in the @MainActor init for previews/tests
        // that omit a store.
        let store = store ?? .inMemory()
        self.users = users
        self.store = store
        // Snapshot the persisted state once: the viewer keeps stable seen/liked sets for its
        // session and writes changes through to the store. These are copies, so the viewer does
        // not observe the store — later store changes never reshuffle an open viewer.
        self.viewedStoryIDs = store.viewedStoryIDs
        self.likedStoryIDs = store.likedStoryIDs

        let boundedUserIndex = users.indices.contains(initialUserIndex) ? initialUserIndex : 0
        let initialStoryIndex = users.indices.contains(boundedUserIndex)
            ? Self.firstUnviewedStoryIndex(in: users[boundedUserIndex], viewedStoryIDs: store.viewedStoryIDs)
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

    /// Whether the current story's image has resolved—loaded (from cache or network) or failed.
    /// The progress timer holds at 0 until this is true, so a slow-loading image can't tick past
    /// and be marked viewed before the user has actually seen it.
    var isCurrentStoryReady: Bool {
        guard hasStories else { return false }
        let id = currentStory.id
        return loadedStoryIDs.contains(id) || failedStoryIDs.contains(id)
    }

    var isCurrentStoryLiked: Bool {
        likedStoryIDs.contains(currentStory.id)
    }

    /// What VoiceOver reads for the story on screen: who posted it, where it sits in their run
    /// and how long ago it was posted, e.g. "maya, story 2 of 3, 5 hours ago".
    func currentStoryAccessibilityLabel(relativeTo now: Date = .now) -> String {
        guard hasStories else { return "" }
        let posted = RelativeDateTimeFormatter().localizedString(for: currentStory.createdAt, relativeTo: now)
        return "\(currentUser.username), story \(currentStoryIndex + 1) of \(currentUser.stories.count), \(posted)"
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

    /// Forward-looking image URLs to warm before the viewer reaches them:
    /// the next two stories of the current user, then the next user's first
    /// unviewed story (the face the cube reveals).
    func upcomingImageURLs() -> [URL] {
        guard hasStories else { return [] }
        var urls: [URL] = []

        let stories = currentUser.stories
        for offset in 1...2 {
            let index = currentStoryIndex + offset
            guard stories.indices.contains(index) else { break }
            urls.append(stories[index].imageURL)
        }

        if let nextUserIndex = adjacentUserIndex(offset: 1) {
            let nextUser = users[nextUserIndex]
            let firstIndex = Self.firstUnviewedStoryIndex(in: nextUser, viewedStoryIDs: viewedStoryIDs)
            if nextUser.stories.indices.contains(firstIndex) {
                urls.append(nextUser.stories[firstIndex].imageURL)
            }
        }
        return urls
    }

    func markCurrentStoryViewed() {
        guard hasStories else { return }

        viewedStoryIDs.insert(currentStory.id)
        store.markViewed(currentStory)
    }

    /// Call whenever the on-screen story changes. A story counts as seen only once its image is
    /// on screen, so this marks it viewed only if that image has already loaded — for example on
    /// a neighbouring cube face, whose image view won't report loading again once it becomes the
    /// active one. Otherwise `markStoryImageLoaded(_:)` marks it when the image arrives. A story
    /// whose image failed is never marked viewed: the user only saw a placeholder.
    func markCurrentStoryViewedIfImageLoaded() {
        guard hasStories, loadedStoryIDs.contains(currentStory.id) else { return }
        markCurrentStoryViewed()
    }

    /// A story's image finished loading (from cache or network). Warms the loading-placeholder
    /// and progress-timer gates, and—when it's the story on screen—marks it viewed now that the
    /// user is actually seeing it rather than a spinner.
    func markStoryImageLoaded(_ storyID: String) {
        loadedStoryIDs.insert(storyID)
        guard hasStories, storyID == currentStory.id else { return }
        markCurrentStoryViewed()
    }

    /// A story's image failed to load. Releases the progress-timer gate so the viewer doesn't
    /// hang forever on an image that never arrives; the placeholder stays in place.
    func markStoryImageFailed(_ storyID: String) {
        failedStoryIDs.insert(storyID)
    }

    @discardableResult
    func toggleLike() -> Bool {
        guard hasStories else { return false }

        let shouldLike = !isCurrentStoryLiked
        setCurrentStoryLiked(shouldLike)
        return shouldLike
    }

    @discardableResult
    func like() -> Bool {
        guard hasStories, !isCurrentStoryLiked else { return false }

        setCurrentStoryLiked(true)
        return true
    }

    /// Driven by the progress timer. Returns `true` when nothing is left to show and the
    /// viewer should dismiss. No-ops while a transition, drag, or hold is in progress.
    func advanceProgress() -> Bool {
        guard hasStories, isCurrentStoryReady, !isTransitioning, !isDragging, !isPaused else { return false }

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

    private func setCurrentStoryLiked(_ liked: Bool) {
        if liked {
            likedStoryIDs.insert(currentStory.id)
        } else {
            likedStoryIDs.remove(currentStory.id)
        }

        store.setLiked(currentStory, liked: liked)
    }

    private static func firstUnviewedStoryIndex(in user: User, viewedStoryIDs: Set<String>) -> Int {
        user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
    }
}
