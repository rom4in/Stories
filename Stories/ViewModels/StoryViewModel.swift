import Combine
import Foundation
import SwiftData

@MainActor
final class StoryViewModel: ObservableObject {

    let users: [User]
    let storyDuration = 5.0

    @Published var message = ""
    @Published private(set) var currentUserIndex: Int
    @Published private(set) var currentStoryIndex: Int
    @Published private(set) var progress = 0.0
    @Published private(set) var viewedStoryIDs: Set<String>

    init(users: [User], initialUserIndex: Int, viewedStoryIDs: Set<String>) {
        self.users = users
        self.viewedStoryIDs = viewedStoryIDs

        let boundedUserIndex = users.indices.contains(initialUserIndex) ? initialUserIndex : 0
        let initialStoryIndex = users.indices.contains(boundedUserIndex)
            ? Self.firstUnviewedStoryIndex(in: users[boundedUserIndex], viewedStoryIDs: viewedStoryIDs)
            : 0

        currentUserIndex = boundedUserIndex
        currentStoryIndex = initialStoryIndex
    }

    var hasStories: Bool {
        users.indices.contains(currentUserIndex) && !users[currentUserIndex].stories.isEmpty
    }

    var currentUser: User {
        users[currentUserIndex]
    }

    var currentStory: Story {
        currentUser.stories[currentStoryIndex]
    }

    func markCurrentStoryViewed(in modelContext: ModelContext) {
        guard hasStories else { return }

        progress = 0
        viewedStoryIDs.insert(currentStory.id)
        ViewedStoryStore.markViewed(currentStory, in: modelContext)
    }

    func progressValue(for index: Int) -> Double {
        if index < currentStoryIndex { return 1 }
        if index > currentStoryIndex { return 0 }
        return progress
    }

    func advanceProgress() -> Bool {
        guard hasStories else { return false }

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
        } else if let previousUserIndex = previousUserIndex() {
            currentUserIndex = previousUserIndex
            currentStoryIndex = users[previousUserIndex].stories.count - 1
        } else {
            progress = 0
        }
    }

    func showNextStory() -> Bool {
        if currentStoryIndex < currentUser.stories.count - 1 {
            currentStoryIndex += 1
            return false
        } else if let nextUserIndex = nextUnviewedUserIndex() {
            currentUserIndex = nextUserIndex
            currentStoryIndex = Self.firstUnviewedStoryIndex(
                in: users[nextUserIndex],
                viewedStoryIDs: viewedStoryIDs
            )
            return false
        } else {
            return true
        }
    }

    private func nextUnviewedUserIndex() -> Int? {
        users.indices.dropFirst(currentUserIndex + 1).first { index in
            ViewedStoryStore.hasUnviewedStory(
                for: users[index],
                viewedStoryIDs: viewedStoryIDs
            )
        }
    }

    private func previousUserIndex() -> Int? {
        users.indices.prefix(currentUserIndex).reversed().first { index in
            !users[index].stories.isEmpty
        }
    }

    private static func firstUnviewedStoryIndex(in user: User, viewedStoryIDs: Set<String>) -> Int {
        user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
    }
}
