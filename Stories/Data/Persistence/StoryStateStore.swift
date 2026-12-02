import Foundation
import Observation
import os
import SwiftData

/// Single source of truth for seen / liked story state.
///
/// It loads the persisted IDs into memory once at launch, serves every read from those
/// in-memory sets, and writes through to SwiftData. Being `@Observable` lets the home rail
/// observe seen-state changes directly (any view that reads `viewedStoryIDs`, including through
/// `hasUnviewedStory(for:)`, re-renders when it changes), so the views never touch `@Query` or
/// the `@Model` records — SwiftData stays confined to this type.
@MainActor
@Observable
final class StoryStateStore {
    private(set) var viewedStoryIDs: Set<String> = []
    private(set) var likedStoryIDs: Set<String> = []

    // Hold the container, not just the context: a `ModelContext` does not keep its container
    // alive, so storing only the context would leave writes hitting a deallocated store.
    @ObservationIgnored private let modelContainer: ModelContainer
    @ObservationIgnored private let modelContext: ModelContext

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

    // Each write checks membership before mutating: an in-place `insert`/`remove` on an
    // observed property notifies observers even when it changes nothing, which would re-render
    // the home rail for a story that was already seen (or liked).

    func markViewed(_ story: Story) {
        guard !viewedStoryIDs.contains(story.id) else { return }
        viewedStoryIDs.insert(story.id)
        modelContext.insert(ViewedStoryRecord(storyID: story.id))
        saveChanges()
    }

    func setLiked(_ story: Story, liked: Bool) {
        guard likedStoryIDs.contains(story.id) != liked else { return }
        if liked {
            likedStoryIDs.insert(story.id)
            modelContext.insert(LikedStoryRecord(storyID: story.id))
        } else {
            likedStoryIDs.remove(story.id)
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
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Stories",
        category: "StoryStateStore"
    )

    /// On-disk store for the running app.
    ///
    /// Seen/liked state isn't worth crashing over: if the on-disk store can't be opened (a
    /// corrupt file, a full disk, an incompatible schema), the app logs it and carries on with an
    /// in-memory store, so state just doesn't outlive this launch. `makeContainer` is injectable
    /// so tests can exercise that fallback.
    static func persistent(
        makeContainer: () throws -> ModelContainer = {
            try ModelContainer(for: ViewedStoryRecord.self, LikedStoryRecord.self)
        }
    ) -> StoryStateStore {
        do {
            return StoryStateStore(modelContainer: try makeContainer())
        } catch {
            logger.error("Couldn't open the on-disk story state, using memory instead: \(String(describing: error), privacy: .public)")
            return inMemory()
        }
    }

    /// Ephemeral store for previews, tests and the `persistent()` fallback — same behaviour,
    /// nothing touches disk.
    static func inMemory() -> StoryStateStore {
        do {
            return StoryStateStore(
                modelContainer: try ModelContainer(
                    for: ViewedStoryRecord.self, LikedStoryRecord.self,
                    configurations: ModelConfiguration(isStoredInMemoryOnly: true)
                )
            )
        } catch {
            // With no file involved, this can only fail if the model types themselves are
            // invalid: a programming error that should stop the app in development.
            preconditionFailure("Couldn't create the in-memory story state store: \(error)")
        }
    }
}
