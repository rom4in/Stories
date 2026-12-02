# How AI was used

I used [Claude Code](https://claude.com/claude-code) as a pair programmer on 2 December 2026, when I added the networking layer and polished the app for review (PRs #18–#27). Every commit it wrote ends with a `Co-Authored-By: Claude` trailer, so you can list them with:

```sh
git log --grep "Co-Authored-By: Claude"
```

## How I worked with it

- **I set the plan and the constraints.** For example: host the JSON on GitHub, check connectivity before loading, no caching and no bundled fallback (to behave like a live server), and deliver it as small PRs. Claude proposed options with trade-offs. I picked one, and it implemented each PR with tests.
- **Rules for the agent live in [`AGENTS.md`](AGENTS.md):** MVVM, the Observation framework, a branch per PR, and tests for all new logic.
- **I merged every PR myself and tested the app on a device.** Running it in airplane mode is how I found that it didn't recover once the connection came back. That led to pull-to-refresh and the automatic retry.
- **Not everything got built.** I asked how a feed app should handle losing connection mid-session, then chose to document it as a possible upgrade in the README to keep the app simple.

## A few of my prompts (verbatim)

> I want to add Networking capabilities, so the bundled JSON should be hosted on Github and retrieved at app launch. We are going to add a new service, tests and error states.
>
> Let's plan for this with a small roadmap and micro PRs first.

> add AGENTS.md.
>
> * SwiftUI + MVVM
> * always create a branch per PR
> * all new code should be tested

> what if the user looses connection after 1 min and keeps scrolling?

> let's just make a note in readMe for now as a possible upgrade. I want to keep the app simple here but make the reviewers of this code that we thought about this edge case

> launched the app on airplane mode, there is no retry button.
> turned airplane mode off and the app doesn't recover. we should at least enable that with .refreshable()

> can you do a final review on the repo to make sure there is no mistake?
