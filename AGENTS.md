# AGENTS.md

Guidance for coding agents working in this repository. See `README.md` for the feature overview and architecture details.

## Stack & architecture

- **SwiftUI + MVVM.** Views are thin and declarative; state and logic live in view models with read-only state and intent methods.
- **Use the Observation framework (`import Observation`), not Combine's `ObservableObject`.** New observable types are `@MainActor @Observable final class` with plain `private(set) var` state (no `@Published`).
  - Views own a view model with `@State`, receive one as a plain `let`/`var`, use `@Bindable` when they need bindings, and use `@Environment(Type.self)` for shared objects. Don't use `@StateObject`, `@ObservedObject`, or `@EnvironmentObject` in new code.
  - Mark properties that shouldn't trigger view updates (injected dependencies, caches, tasks) with `@ObservationIgnored`.
  - Some existing types (`HomeViewModel`, `StoryViewModel`, `StoryStateStore`) still use `ObservableObject`. When you substantially change one of them, migrate it to `@Observable` in the same PR, with its tests.
  - No business logic in views. If a view needs to decide something, move it into its view model (or a lower layer) so it can be tested.
  - View models take their dependencies through `init` with live defaults (e.g. `HomeViewModel(loadStories: .live)`, `StoryViewModel(…, store:)`), so tests can inject fakes.
- **Layers** (keep dependencies pointing inward):
  - `Stories/Domain/` — repository protocols and use cases (`LoadStoriesUseCase` is a struct of closures for lightweight DI).
  - `Stories/Data/` — data sources, repositories, and `StoryStateStore` (the single source of truth for seen/liked state).
  - `Stories/Persistence/` — SwiftData `@Model` records. SwiftData is confined to `StoryStateStore`; views never use `@Query` or touch records directly.
  - `Stories/Views/` — screens grouped by feature, each with its view model alongside.
  - `Stories/Styles/`, `Stories/Extensions/` — reusable modifiers, transitions, and helpers.
- Kingfisher is used for image loading/caching/prefetching only — not for core Stories behaviour.

## Workflow

- **Always create a branch per PR.** Never commit directly to `main`. Branch from an up-to-date `main` using the `romain/<short-topic>` naming convention (e.g. `romain/story-load-error`), keep each PR to one focused change, and open the PR against `main`.

## Testing

- **All new code must be tested.** Any new or changed logic (view models, use cases, repositories, stores, helpers) ships with tests in the same PR. Bug fixes include a test that reproduces the bug.
- Tests live in `StoriesTests/` and use **Swift Testing** (`import Testing`, `@Test`, `#expect`), not XCTest. Mark suites `@MainActor` when testing main-actor types.
- Tests must not hit the network. Use the fixtures in `StoriesTests/TestSupport.swift` (`Fixture.user`, `Fixture.users`, `Fixture.story`) and `StoryStateStore.inMemory()` for persistence.
- Inject fakes through initializers (e.g. a custom `LoadStoriesUseCase`) rather than reaching into globals.
- Pure SwiftUI layout code (views, modifiers) doesn't need unit tests, which is another reason to keep logic out of views.
- Run the full suite before opening a PR and make sure it passes:

```sh
xcodebuild -project Stories.xcodeproj -scheme Stories \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

If that simulator isn't installed, use any iPhone from `xcrun simctl list devices available`.
