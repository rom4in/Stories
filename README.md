# Stories

[![Tests](https://github.com/rom4in/Stories/actions/workflows/tests.yml/badge.svg)](https://github.com/rom4in/Stories/actions/workflows/tests.yml)

An Instagram-style Stories feature built with SwiftUI.

## Features

- **Story list** — a horizontal rail of users, each with a seen/unseen ring. The rail paginates infinitely by repeating the seeded dataset with stable identities.
- **Story viewer** — full-screen viewer with per-story progress segments, opened via a hero/zoom transition from the tapped avatar and a 3D cube fold when paging between users.
- **Gestures** — tap to advance / go back, hold to pause, double-tap to like, swipe horizontally between users, swipe down to dismiss.
- **Like & seen state** — like/unlike a story, and a story is marked seen once its image is actually on screen. Both **persist across app sessions**.
- **Load & error states** — the rail shimmers while stories load. If loading fails, it shows what went wrong (offline, timeout, server or unreadable data) with its own icon and a **Retry** button; pulling the feed down retries too. An offline or timed-out load also retries by itself as soon as the network comes back, so turning airplane mode off recovers the feed without a tap.
- **Accessibility** — VoiceOver reads each avatar's name and whether it has a new story. In the viewer it reads who posted the story, its position and age; swipe up or down to change story, use the Like and Close actions, or scrub to dismiss. With Reduce Motion on, the cube fold becomes a flat slide.

## Architecture

The code is organised into layers so the logic is testable in isolation:

- **Domain** (`Domain/`) — `StoryRepository` and `LoadStoriesUseCase` form the loading seam; `LoadStoriesUseCase` is a small struct of closures for lightweight dependency injection. `StoryLoadError` and the `ConnectivityMonitor` protocol describe failures and network availability.
- **Data** (`Data/`) — `NetworkConnectivityMonitor` answers one-off connectivity checks with `NWPathMonitor` and streams path changes from a long-lived one that stops when the stream ends. `URLSessionHTTPClient` (behind the `HTTPClient` protocol) sends requests through an ephemeral, no-cache `URLSession` and leaves status-code checks to its caller. `RemoteStoryRepository` fetches `StoryEndpoint.live` through it, decodes the JSON off the main actor, treats any non-2xx status as a server error and throws every failure as a `StoryLoadError`. `LoadStoriesUseCase.live` loads through it. `InfiniteStoryItems` builds the repeating rail, preserving stable row identities so seen/liked state stays consistent as the data repeats.
- **State & persistence** — `StoryStateStore` is the single `@MainActor` `@Observable` source of truth for seen/liked state. It loads the persisted IDs into in-memory sets at launch, serves reads from them, and writes through to the SwiftData `@Model` records (`ViewedStoryRecord` / `LikedStoryRecord`). SwiftData is confined entirely to this type, so no view touches `@Query` or the records. If the on-disk store can't be opened, it logs the error and falls back to an in-memory store rather than crashing.
- **Presentation** (`Views/`) — MVVM. `HomeViewModel` owns the load state (connectivity check, errors, retry, automatic retry on reconnect) and pagination, and `HomeView` renders each state: `StoriesListPlaceHolder` while loading, `StoriesListErrorView` on failure; `StoryViewModel` owns the viewer's state machine (progress timer, navigation, like/seen). The home rail observes `StoryStateStore` for live seen-state updates; the viewer snapshots its state on open and writes changes back through the store.

## Image loading

Kingfisher handles remote image loading, caching, and prefetching of upcoming stories. It is used only for image infrastructure, not for any of the core Stories behaviour. Images are deterministic `picsum.photos` URLs, so every user keeps the same avatar and stories across launches.

## Data

The app fetches `v1/stories.json` from the public [`rom4in/stories-api`](https://github.com/rom4in/stories-api) repo (served by raw.githubusercontent.com) at launch. It seeds 30 users with stable IDs. Nothing is bundled or cached, so a failed load surfaces as an error; GitHub's CDN caches the file for about 5 minutes, so an edit there can take that long to appear. Image URLs are remote rather than bundled assets, and "pagination" is simulated by repeating this dataset infinitely.

`#Preview`s don't touch the network: they use the in-code users in `User.previews` (and `LoadStoriesUseCase.preview` for `HomeView`). `HomeView` also has loading, offline and server-error previews, and `StoriesListErrorView` has one per error case.

## Testing

A `StoriesTests` target (Swift Testing) covers the logic with no network — SwiftData appears only as a fast in-memory store:

- `InfiniteStoryItemsTests` — pagination and wrap-around math.
- `StoryViewModelTests` — initial position, progress-timer gating (image-ready / failed / paused), navigation, like/seen state written through to the store, that a story only counts as seen once its image has loaded (never for a failed image), and the story's VoiceOver label.
- `StoryStateStoreTests` — real SwiftData round-trips against an in-memory container (state survives a reload, idempotent writes, ring logic, and falling back to memory when the on-disk store can't open).
- `HomeViewModelTests` — the load state (success, errors mapped to `StoryLoadError`, offline without a request, retry, overlapping and cancelled loads, retrying on reconnect only for connection failures and only on a change back to connected), pagination thresholds, and rail↔viewer alignment.
- `StoryLoadErrorTests` / `StoryLoadErrorDisplayTests` — how thrown errors map onto `StoryLoadError`, the message each case shows, which cases are worth retrying when the network returns, and the icon the error state uses (offline looks different, and every symbol exists).
- `ConnectivityMonitorTests` — which network path states count as connected, and that the live monitor answers and streams without hanging.
- `HTTPClientTests` — responses, error statuses and transport failures through a stub `URLProtocol` (`StubURLProtocol`), plus checks that nothing is cached between requests.
- `LoadStoriesUseCaseTests` — the use case passes a repository's users and errors through, the preview data is usable, and the app bundle ships no `stories.json`.
- `RemoteStoryRepositoryTests` — 2xx success, non-2xx, unreadable bodies, transport failures and cancellation through a stub `HTTPClient`, plus end-to-end checks through the real client; `StoryEndpointTests` covers the endpoint URL.

Run with **⌘U**, or:

```sh
xcodebuild -project Stories.xcodeproj -scheme Stories \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Any iPhone simulator works: if you don't have an iPhone 17, swap in a name from `xcrun simctl list devices available`.

GitHub Actions runs the same suite on every pull request and push to `main` (`.github/workflows/tests.yml`), on an iPhone simulator from the newest iOS runtime installed on the runner.

## AI usage

I used Claude Code as a pair programmer for the networking layer and the final polish. [`AI_USAGE.md`](AI_USAGE.md) explains where and how, with a few of the prompts I used.

## Assumptions & trade-offs

- The "backend" is a static JSON file on GitHub, repeated to provide endless pagination.
- The message field and share button in the viewer are non-functional UI placeholders.
- `HomeView` owns the hero/zoom presentation directly; if this grew it would be worth extracting into a dedicated transition coordinator.

## Possible upgrades

**Losing connection mid-session.** `ConnectivityMonitor` checks connectivity before each load, and `HomeView` keeps observing path changes so a load that failed offline (or timed out) retries when the connection returns. Once the story list has loaded, those changes are ignored: if the connection drops, scrolling keeps working because the rail repeats data already in memory. Images already downloaded still show from Kingfisher's cache; new ones keep their placeholder, and no offline message appears. This was a deliberate choice to keep the app simple. A production feed app would typically:

- Use the connectivity stream the app already observes (`NWPathMonitor` is push-based, so the system reports changes as they happen at negligible cost, with no polling timer) to show a small "No connection" banner while offline, rather than a full-screen error over content that's already visible.
- Reload failed images automatically once the connection returns, and offer tap-to-retry on an image that failed.
- Show the last loaded feed instantly on launch. This app intentionally has no offline cache, so it behaves like a live server with real error states.
