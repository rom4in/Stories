# Stories

Instagram Stories-style SwiftUI technical test.

## Architecture

- `User` and `Story` are small `Codable` domain models loaded from the bundled `stories.json`.
- `StoryDataSource` owns bundle loading and JSON decoding so the app does not hardcode users in views.
- `ViewedStoryRecord` is a SwiftData model that persists viewed stories by stable story ID.
- `ViewedStoryStore` keeps viewed-state lookup and persistence out of the SwiftUI view bodies.
- `InfiniteStoryItems` repeats the 30 seeded users into a large virtual rail while preserving stable row identities.

## Image Loading

Kingfisher is used for remote image loading and cache management. This keeps the assignment focused on the core Stories feature instead of rebuilding image caching.

Images are deterministic `picsum.photos` URLs, so every user keeps the same avatar and stories across app launches.

## Current Scope

Implemented:

- Data-backed story rail with 30 synthetic users.
- Repeating horizontal story list.
- Kingfisher-backed avatars and story images.
- Story viewer with progress segments.
- Lightweight tap zones for previous/next story navigation.
- SwiftData persistence for viewed/unviewed story state.

Deferred intentionally:

- Like/unlike persistence.
- Full Instagram gesture system.
- Real API pagination.

## Verification

Build:

```sh
xcodebuild -project Stories.xcodeproj -scheme Stories -destination generic/platform=iOS build
```

Useful focused scenarios:

- `stories.json` decodes into 30 users with stable story IDs.
- Viewed story IDs survive relaunch via SwiftData.
- Opening all stories for a user changes their avatar ring from unseen to seen.
- The story rail continues past the initial 30 users by repeating the same dataset.
