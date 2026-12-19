---
name: nn-version-kit
description: NnVersionKit and NnVersionKitUI Swift API reference for app and CLI version checking and update prompts. USE WHEN checking app version, checking for CLI tool updates, VersionChecker, BackgroundVersionChecker, background update check, once-a-day CLI update notice, HomebrewVersionLoader, Homebrew tap version lookup, forced update UI, checkingAppVersion view modifier, VersionUpdatePolicy, forcing updates by version range, update available status, VersionUpdateStatus, onStatus callback, UI test version seeding, StaticVersionLoader, VersionLoader, AppStoreVersionLoader, DeviceBundleVersionLoader, VersionNumber comparison, App Store version lookup, VersionKitError.
user-invocable: true
---

# NnVersionKit

Swift package that detects when an app update is available by comparing the installed version against the App Store, a Homebrew tap, or any custom source. SwiftUI apps get a view modifier that swaps in an update prompt; CLI tools run the same check without SwiftUI.

**Dependency:** `https://github.com/nikolainobadi/NnVersionKit.git` (from: `3.0.0`)
**Platforms:** iOS 17+, macOS 14+ | **Swift:** 6.0

This skill lives inside the NnVersionKit repo at `Skills/nn-version-kit/`, so the API it documents is the API in `Sources/` alongside it.

## Libraries

| Product / import | Use for | Contains |
|------------------|---------|----------|
| `NnVersionKit` | CLI tools, UI test targets, non-UI code | Models, loaders, `VersionChecker`, `BackgroundVersionChecker`, `NnVersionKitEnvironment`. No SwiftUI. |
| `NnVersionKitUI` | SwiftUI apps | `checkingAppVersion` modifiers; re-exports `NnVersionKit`, so one import is enough |

## Context Files

| File | Purpose | Load When |
|------|---------|-----------|
| `VersionLoaderApi.md` | VersionLoader protocol, AppStoreVersionLoader, DeviceBundleVersionLoader, HomebrewVersionLoader, SwiftUI `checkingAppVersion` modifiers | Integrating version checks, building custom loaders, adding update prompts |
| `VersionModelApi.md` | VersionNumber, VersionUpdatePolicy, VersionUpdateStatus, VersionKitError, VersionNumberHandler, VersionChecker, VersionCheckResult, BackgroundVersionChecker | Parsing or comparing version numbers, choosing an update policy, classifying update status, running a check without UI, showing a CLI update notice without waiting, handling errors |
| `TestingApi.md` | StaticVersionLoader, NnVersionKitEnvironment, `enableUITestSeeding` | Driving the update UI deterministically in UI tests by seeding device/online versions |
| `Migration.md` | 2.x → 3.0.0: modifiers move to `NnVersionKitUI`. 1.x → 2.0.0: `VersionNumberType` → `VersionUpdatePolicy` | Upgrading an existing integration from 1.x or 2.x |

## Quick Reference

- `View.checkingAppVersion(bundle: .main) { UpdateView() }` — primary SwiftUI entry point; **replaces** content with the update view when an update is required
- `View.checkingAppVersion(bundle: .main) { status, version in ... }` — report-only overload; presents nothing, hands every status to `onStatus` so the client owns all UI
- `VersionLoader` protocol (`loadVersionNumber() async throws -> VersionNumber`) — conform for custom version sources
- `AppStoreVersionLoader(bundleId:)` — fetches the published version via the iTunes Lookup API
- `DeviceBundleVersionLoader(bundle:)` — reads `CFBundleShortVersionString` from Info.plist
- `HomebrewVersionLoader(tap:package:)` — reads an explicit `version "x.y.z"` declaration for a `.cask` or `.formula` in a public GitHub tap
- `VersionChecker.check(device:online:policy:)` — awaits a fresh check without UI and returns a `VersionCheckResult`
- `BackgroundVersionChecker(installedVersion:online:cacheName:policy:)` — call `refreshIfNeeded()` at command start and `claimUpdateNotice()` just before displaying a notice. The notice uses cached results, defaults to a one-day interval, and never waits for the network. `policy` decides which releases give a notice, and defaults to `.patch(allowedPreviousVersions: 0)` (any newer version).
- `VersionUpdatePolicy` — `.majorOnly` (default, except in `BackgroundVersionChecker`), `.minor(allowedPreviousVersions:)`, `.patch(allowedPreviousVersions:)`; a new major always forces, sub-levels tolerate a window of recent releases. In `BackgroundVersionChecker` it only decides when to offer a notice
- `VersionNumberHandler.versionUpdateIsRequired(...policy:)` — returns whether an update is required under a `VersionUpdatePolicy`
- `VersionUpdateStatus` — `.upToDate` / `.updateAvailable` / `.updateRequired`; delivered via the `onStatus` callback on `checkingAppVersion`, or computed directly with `VersionNumberHandler.versionStatus(...)`
- `StaticVersionLoader(version:)` / `NnVersionKitEnvironment` — fixed-version loader and launch-environment seeding for UI tests (`enableUITestSeeding`)
- `VersionKitError` — `.missingNumber`, `.invalidBundleId`, `.missingDeviceVersionString`, `.unableToFetchVersionFromAppStore`

## Examples

- "Add a forced update prompt when a new App Store version ships" -> Loads `VersionLoaderApi.md`
- "Compare two version strings to decide if an update is required" -> Loads `VersionModelApi.md`
- "Create a custom VersionLoader backed by Firebase Remote Config" -> Loads `VersionLoaderApi.md`
- "Show a soft 'update available' banner when the user is behind but not forced" -> Loads `VersionModelApi.md` + `VersionLoaderApi.md`
- "Seed app versions to UI test the forced update screen" -> Loads `TestingApi.md`
- "Prompt users of my Homebrew-distributed macOS app to update" -> Loads `VersionLoaderApi.md`
- "Tell CLI users when a newer Homebrew version is out" -> Loads `VersionModelApi.md` + `VersionLoaderApi.md`
- "Show an update notice once a day without slowing my CLI down" -> Loads `VersionModelApi.md` + `VersionLoaderApi.md`
- "Upgrade my app from NnVersionKit 2.x to 3.0.0" -> Loads `Migration.md`
