import Foundation
import SwiftData
import Combine

/// Single source of truth for seen / liked story state.
///
/// It loads the persisted IDs into memory once at launch, serves every read from those
/// in-memory sets, and writes through to SwiftData. Being the one `ObservableObject` here
/// lets the home rail observe seen-state changes directly, so the views never touch `@Query`
/// or the `@Model` records — SwiftData stays confined to this type.
@MainActor
final class StoryStateStore: ObservableObject {
    @Published private(set) var viewedStoryIDs: Set<String> = []
    @Published private(set) var likedStoryIDs: Set<String> = []

    // Hold the container, not just the context: a `ModelContext` does not keep its container
    // alive, so storing only the context would leave writes hitting a deallocated store.
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        self.modelContext = modelContainer.mainContext
        loadPersistedState()
    }

    /// True while any of the user's stories is still unseen — drives the avatar ring.
    func hasUnviewedStory(for user: User) -> Bool {
        user.stories.contains { !viewedStoryIDs.contains($0.id) }
    }

    func isLiked(_ story: Story) -> Bool {
        likedStoryIDs.contains(story.id)
    }

    func markViewed(_ story: Story) {
        guard viewedStoryIDs.insert(story.id).inserted else { return }
        modelContext.insert(ViewedStoryRecord(storyID: story.id))
        saveChanges()
    }

    func setLiked(_ story: Story, liked: Bool) {
        if liked {
            guard likedStoryIDs.insert(story.id).inserted else { return }
            modelContext.insert(LikedStoryRecord(storyID: story.id))
        } else {
            guard likedStoryIDs.remove(story.id) != nil else { return }
            if let record = likedRecord(for: story.id) {
                modelContext.delete(record)
            }
        }
        saveChanges()
    }

    // MARK: - Persistence

    /// The in-memory sets mirror what's on disk — seeded from it at launch, updated on every write —
    /// so they, not a query, decide whether a write is needed. Records carry a `.unique` storyID, so
    /// an insert is an idempotent upsert. The dataset is tiny, so the one case that needs the stored
    /// object (deleting a like) filters a full fetch rather than running a `#Predicate`.

    private func loadPersistedState() {
        do {
            viewedStoryIDs = Set(try modelContext.fetch(FetchDescriptor<ViewedStoryRecord>()).map(\.storyID))
            likedStoryIDs = Set(try modelContext.fetch(FetchDescriptor<LikedStoryRecord>()).map(\.storyID))
        } catch {
            assertionFailure("Failed to load story state: \(error)")
        }
    }

    private func likedRecord(for storyID: String) -> LikedStoryRecord? {
        let records = (try? modelContext.fetch(FetchDescriptor<LikedStoryRecord>())) ?? []
        return records.first { $0.storyID == storyID }
    }

    private func saveChanges() {
        do {
            try modelContext.save()
        } catch {
            assertionFailure("Failed to persist story state: \(error)")
        }
    }
}

extension StoryStateStore {
    /// On-disk store for the running app.
    static func persistent() -> StoryStateStore {
        StoryStateStore(
            modelContainer: try! ModelContainer(for: ViewedStoryRecord.self, LikedStoryRecord.self)
        )
    }

    /// Ephemeral store for previews and tests — same behaviour, nothing touches disk.
    static func inMemory() -> StoryStateStore {
        StoryStateStore(
            modelContainer: try! ModelContainer(
                for: ViewedStoryRecord.self, LikedStoryRecord.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
        )
    }
}
