# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

NnVersionKit is a Swift Package that detects when an app update is available by comparing the
installed version against the App Store, a Homebrew tap, or any custom source. SwiftUI apps get a view
modifier that either swaps in an update prompt or reports the result to the client; command-line tools
run the same check without any UI. iOS 17+, macOS 14+,
Swift 6.0, no external dependencies.

## Building and Testing

```bash
swift build
swift test
swift build -c release
swift package clean
```

Open in Xcode with `open .swiftpm/xcode/package.xcworkspace`.

## Architecture

Two libraries, one target each:

- **`NnVersionKit`** (`Sources/NnVersionKit/`) is the UI-free core: `Model/`, `Utilities/`, `Loaders/`.
  **It must never import SwiftUI**, so command-line tools can depend on it alone.
- **`NnVersionKitUI`** (`Sources/NnVersionKitUI/`) holds `ViewModifier/` and depends on the core.
  Clients calling `checkingAppVersion` depend on the `NnVersionKitUI` product and import that module.
  `Exports/Exports.swift` re-exports the core with `@_exported import`.

Tests mirror this in `Tests/NnVersionKitTests/` and `Tests/NnVersionKitUITests/`. Core internals the UI
target needs (`VersionKitLogger`, the seeded-loader functions) are `package` access, not `public`.

**`Model/`** — the value types. `VersionNumber` is an `Equatable, Comparable, Sendable, Identifiable`
triple of major/minor/patch; `Comparable` makes `device < online` a holistic "is the device behind"
check, and `Identifiable` (`id` is `stringFormat`) lets a version drive `.sheet(item:)`.
`VersionUpdatePolicy` decides how far behind is too far, `VersionUpdateStatus` is the three-way
outcome, `VersionCheckResult` pairs it with both versions, and `VersionKitError` holds the package's
errors. `HomebrewVersionError` is separate because adding cases to `VersionKitError` would break clients
that switch over it exhaustively. `VersionNumberType` is internal —
it exists only as a parsing index and is deliberately not public.

**`Utilities/`** — `VersionChecker.check(...)` loads the device version first, then the online version.
It applies `.majorOnly` by default and propagates loader errors unchanged.
`BackgroundVersionChecker` looks up only the online version for CLI update notices. Call
`refreshIfNeeded()` at command start and `claimUpdateNotice()` when ready to display a notice. Neither
call waits for the network. A failed refresh preserves the last successful result, which can still
supply a notice. The `interval` (one day by default) controls when a saved check is due for refresh and
how often a notice can be claimed. The initializer's `policy` defaults to
`.patch(allowedPreviousVersions: 0)` (any newer version). It only affects notice eligibility.
`claimUpdateNotice()` evaluates it with `VersionNumberHandler.versionUpdateIsRequired(...)` before
recording the claim, so an ignored release leaves the saved notice date alone. The caller owns
presentation. `VersionCheckStorage` is its internal storage protocol, and `FileVersionCheckStorage`
keeps results in the user's Caches folder.
`VersionNumberHandler` is the comparison brain, a namespace enum of statics.
`makeNumber(from:)` parses; `versionUpdateIsRequired(...)` applies the policy; `versionStatus(...)`
wraps that into the three-way `VersionUpdateStatus`. Every loader delegates its parsing here, so
version-string semantics are defined in exactly one place.

**`Loaders/`** — `VersionLoader` is the single-method protocol everything is written against.
`DeviceBundleVersionLoader` reads `CFBundleShortVersionString`, `AppStoreVersionLoader` hits the
iTunes Lookup API, and `StaticVersionLoader` returns a fixed value. `HomebrewVersionLoader` reads a
cask or formula file from a public GitHub tap's default branch. It takes `owner/name` and expects a
literal `version "..."` declaration in the file. `NnVersionKitEnvironment` is
launch-environment seeding for UI tests, and it is opt-in: the modifier only consults it when
`enableUITestSeeding` is `true`, so production never reads the environment.

**`ViewModifier/`** (in `NnVersionKitUI`) — `VersionCheckViewModel` runs `VersionChecker` in a `.task`
and resolves a status. Two modifiers consume it: `VersionCheckViewModifier`
replaces content with `updateView` on `.updateRequired`, and `VersionStatusViewModifier` replaces
nothing and only reports through `onStatus`.

### Two presentation modes, one check

The four `checkingAppVersion` overloads are a 2×2: bundle-convenience vs. two-loader, crossed with
present-`updateView` vs. report-only. The report-only pair takes `onStatus` as a required trailing
closure and never touches the view hierarchy, so a client that wants to own the forced-update
presentation can. Adding a fifth entry point is almost never the right move — extend the 2×2 or the
policy instead.

### Failing open

A loader that throws invokes `onError` and leaves content visible. The update view is never shown on
error. Network failures from `AppStoreVersionLoader` and `HomebrewVersionLoader` propagate **unwrapped** rather than as a
`VersionKitError`.

## Code Standards

Files carry no header comment block.
Public API is marked `public` explicitly; private helpers are grouped under a
`// MARK: - Private Methods` `private extension`. Public declarations carry doc comments with
parameters and a `Throws:` clause where applicable.

## The NnVersionKit Skill

The published API reference skill lives in this repo, at `Skills/nn-version-kit/`. It used to live in
`~/NobadiScripts/NnSkills/MultiPlatform_Skills/` — that path is dead, do not look for it there.

It sits here so that **the API and its documentation change in the same PR.** Kept in separate repos
they drift: the skill goes on describing an API that has since been renamed, and nothing anywhere
reports it.

### The rule

**A PR that changes the public API must also touch `Skills/`.** There is no CI workflow enforcing
this rule. Review behavior changes as well as declarations: the floor arithmetic in
`VersionNumberHandler.versionUpdateIsRequired` decides exactly which devices get forced, and
`Skills/nn-version-kit/skills/nn-version-kit/VersionModelApi.md` documents that arithmetic down to the
worked example.

### Releases set the `version` in `plugin.json`

The release commit sets `version` in `Skills/nn-version-kit/.claude-plugin/plugin.json` to the release's
number. Don't change it by hand or in a feature PR; between releases it stays at the last released version.
The marketplace entry's pinned `ref` still decides which version of the skill people get.

## Releasing

The skill is published through the **`nn-skills-marketplace`** marketplace
(`nikolainobadi/nn-skills-marketplace`), whose entry uses a `git-subdir` source pinned to a **release tag**
of this repo.

Because it is pinned, **doc changes ship on release, not on merge.** Merging a correction to
`Skills/` changes nothing for anyone reading the skill until the next tag. That surprises people —
it is the intended trade (docs always match a shipped version), not a bug.

**The marketplace `ref` bump is a manual cross-repo step.** Update the entry in
`nikolainobadi/nn-skills-marketplace` to the release tag; this repo has no workflow that opens that PR.
Until the marketplace update merges, consumers keep reading the previously pinned release's
documentation.

Tags in this repo are unprefixed (`2.0.0`, not `v2.0.0`); `v1.0.0` is a legacy exception.

