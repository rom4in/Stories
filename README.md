# Stories

An Instagram-style Stories feature built with SwiftUI, for a time-boxed iOS engineering test.

## Features

- **Story list** — a horizontal rail of users, each with a seen/unseen ring. The rail paginates infinitely by repeating the seeded dataset with stable identities.
- **Story viewer** — full-screen viewer with per-story progress segments, opened via a hero/zoom transition from the tapped avatar and a 3D cube fold when paging between users.
- **Gestures** — tap to advance / go back, hold to pause, double-tap to like, swipe horizontally between users, swipe down to dismiss.
- **Like & seen state** — like/unlike a story, and a story is marked seen once its image is actually on screen. Both **persist across app sessions**.

## Architecture

The code is organised into layers with protocol- and closure-based seams so the logic is testable in isolation:

- **Domain** (`Domain/`) — `StoryRepository` and the story-state protocols, plus `LoadStoriesUseCase` and `StoryStateUseCases`, modelled as small structs of closures for lightweight dependency injection.
- **Data** (`Data/`) — `StoryDataSource` loads and decodes the bundled `stories.json` off the main actor; `BundleStoryRepository` adapts it to the domain. `InfiniteStoryItems` builds the repeating rail, preserving stable row identities so viewed/liked state stays consistent as the data repeats.
- **Persistence** (`Persistence/`) — `ViewedStoryRecord` / `LikedStoryRecord` are SwiftData `@Model`s keyed by stable story ID; the stores keep fetch/save out of the view bodies.
- **Presentation** (`Views/`) — MVVM. `HomeViewModel` owns loading and pagination; `StoryViewModel` owns the viewer's state machine (progress timer, navigation, like/seen). Views read persisted state via `@Query` and pass it down; writes go through the `StoryStateUseCases` seam.

## Image loading

Kingfisher handles remote image loading, caching, and prefetching of upcoming stories. It is used only for image infrastructure, not for any of the core Stories behaviour. Images are deterministic `picsum.photos` URLs, so every user keeps the same avatar and stories across launches.

## Data

`stories.json` (bundled, decoded at runtime) seeds 30 users with stable IDs. Per the brief, image URLs are remote rather than bundled assets, and "pagination" is simulated by repeating this dataset infinitely.

## Testing

A `StoriesTests` target (Swift Testing) covers the pure logic with ~30 tests and no SwiftData or network:

- `InfiniteStoryItemsTests` — pagination and wrap-around math.
- `StoryViewModelTests` — initial position, progress-timer gating (image-ready / failed / paused), navigation, and like/seen state + persistence (via a recording test double).
- `HomeViewModelTests` — loading (success / error / idempotency), pagination thresholds, and rail↔viewer alignment.

Run with **⌘U**, or:

```sh
xcodebuild -project Stories.xcodeproj -scheme Stories \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

## Assumptions & trade-offs

- There is no backend; the data source is local JSON repeated to provide endless pagination, as the brief allows.
- The message field and share button in the viewer are non-functional UI placeholders.
- `HomeView` owns the hero/zoom presentation directly; if this grew it would be worth extracting into a dedicated transition coordinator.
