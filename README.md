# NnVersionKit

![Build Status](https://github.com/nikolainobadi/NnVersionKit/actions/workflows/ci.yml/badge.svg)
![Swift Version](https://badgen.net/badge/swift/6.0%2B/purple)
![Platforms](https://img.shields.io/badge/platforms-iOS%2017%2B%20%7C%20macOS%2014%2B-blue)
![License](https://img.shields.io/badge/license-MIT-lightgrey)

## Overview

**NnVersionKit** is a lightweight Swift package for detecting app version changes. It helps compare the locally installed version of your app or tool with the latest version on the App Store or in a Homebrew tap, prompting users to update based on a configurable policy — force on every new major version, or tolerate a window of recent minor/patch releases before requiring an update.

It works in SwiftUI apps, and in command-line tools without importing SwiftUI.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Installation](#installation)
  - [Choosing a Library](#choosing-a-library)
- [Usage](#usage)
  - [Basic SwiftUI Integration](#basic-swiftui-integration)
  - [Responding to an Available Update](#responding-to-an-available-update)
  - [Custom Version Loaders](#custom-version-loaders)
  - [Command-Line Tools](#command-line-tools)
  - [Homebrew Versions](#homebrew-versions)
  - [Comparing Version Numbers Manually](#comparing-version-numbers-manually)
  - [UI Testing](#ui-testing)
  - [Debug Logging](#debug-logging)
- [Claude Code Skill](#claude-code-skill)
- [Contributing](#contributing)
- [License](#license)

## Features

- Retrieve current app version from the local `Info.plist`
- Fetch latest version info from the App Store or a public Homebrew tap
- Check versions without any UI, for command-line tools
- Check in the background and suggest updating at most once a day, without making a command wait
- Force updates by policy — major-only, or tolerate a window of recent minor/patch releases
- A status callback to detect when an update is available but not yet forced
- Async/await-powered version loading
- SwiftUI view modifiers to trigger update UIs
- Seed device and online versions for deterministic UI testing
- Opt-in debug logging for troubleshooting version checks
- Fully tested with lightweight, modern syntax

## Installation

```swift
.package(url: "https://github.com/nikolainobadi/NnVersionKit", from: "3.1.0")
```

### Choosing a Library

| Library | Use it for | Contains |
|---|---|---|
| `NnVersionKit` | Command-line tools, UI test targets, and other non-UI code | Version loaders, update policies, `VersionChecker`, and `BackgroundVersionChecker`. Doesn't import SwiftUI. |
| `NnVersionKitUI` | SwiftUI apps | The `checkingAppVersion` view modifiers, plus everything in `NnVersionKit` |

For a SwiftUI target, add:

```swift
.product(name: "NnVersionKitUI", package: "NnVersionKit")
```

For a command-line tool or UI test target, use `.product(name: "NnVersionKit", package: "NnVersionKit")`.

`NnVersionKitUI` re-exports `NnVersionKit`, so apps only need `import NnVersionKitUI`.

Upgrading from 2.x? See the [migration guide](Skills/nn-version-kit/skills/nn-version-kit/Migration.md).

## Usage

### Basic SwiftUI Integration
Just pass in the main `Bundle` of your app to compare the device version with the current version from the App Store.

By default, only a new **major** version forces an update (`.majorOnly`). Pass a different `VersionUpdatePolicy` to also force updates once the device falls too far behind at the **minor** or **patch** level.
```swift
import NnVersionKitUI

var body: some View {
    ContentView()
        .checkingAppVersion(bundle: .main, updatePolicy: .majorOnly) {
            Text("Please update the app!")
        }
}
```

#### Tolerating a range of recent versions
`.minor` and `.patch` let clients stay a few releases behind the latest before an update is forced. A new major version always forces an update under every policy.

```swift
// Latest is 4.35.0. Force an update only once the device is more than 4 minor
// releases behind — i.e. anything older than 4.31.x. Patch differences are ignored.
.checkingAppVersion(bundle: .main, updatePolicy: .minor(allowedPreviousVersions: 4)) {
    Text("Please update the app!")
}
```

`allowedPreviousVersions: 0` requires the device to be on the latest version at that level. `.patch` additionally forces an update on any new minor version, since patch numbers reset per minor.

### Responding to an Available Update
A forced update replaces your content with the update view. But when the device is behind yet still **within** the accepted range, you often want a softer, non-blocking nudge instead. Pass an `onStatus` handler to receive the result of every check along with the online version.

```swift
@State private var availableVersion: VersionNumber?

var body: some View {
    ContentView()
        // onStatus fires for every check; updateView still handles the forced case.
        .checkingAppVersion(
            bundle: .main,
            updatePolicy: .minor(allowedPreviousVersions: 4),
            onStatus: { status, onlineVersion in
                availableVersion = status == .updateAvailable ? onlineVersion : nil
            }
        ) {
            Text("Please update the app!")
        }
}
```

Apply the modifier **once**. Each application runs its own independent check with its own loaders, so chaining two means two App Store lookups and two stacked update gates.

`VersionUpdateStatus` has three cases: `.upToDate`, `.updateAvailable` (behind but allowed), and `.updateRequired` (forced). For non-SwiftUI code, `VersionChecker.check(device:online:policy:)` returns the same status along with both versions.

#### Owning the update UI yourself
There are two ways to handle an update, and you pick by whether you pass an `updateView`:

1. **Let NnVersionKit present it** — provide `updateView`, and it replaces your content when an update is required (the examples above).
2. **Handle everything yourself** — omit `updateView` and pass `onStatus`. Your content is never replaced; you present the forced update, the soft nudge, or anything else however you like.

```swift
@State private var forcedUpdateVersion: VersionNumber?

var body: some View {
    ContentView()
        // No updateView — NnVersionKit never swaps your content.
        .checkingAppVersion(bundle: .main, updatePolicy: .minor(allowedPreviousVersions: 4), onStatus: { status, onlineVersion in
            forcedUpdateVersion = status == .updateRequired ? onlineVersion : nil
        })
        .fullScreenCover(item: $forcedUpdateVersion) { version in
            MyForcedUpdateScreen(version: version)
        }
}
```

### Custom Version Loaders
If you store your local device version outside of the main `Bundle`, and/or your app isn't on the App Store (or you store the 'online version number' elsewhere), you can simply implement your own `VersionLoader`s to pass into the view modifier.

```swift

let deviceLoader: VersionLoader // your custom implementation
let onlineLoader: VersionLoader // your custom implementation

var body: some View {
    ContentView()
        .checkingAppVersion(deviceVersionLoader: deviceLoader, onlineVersionLoader: onlineLoader) {
            Text("Please update the app!")
        }
}
```
Your custom implementation would simply have to return a `VersionNumber` to conform to `VersionLoader`:

```swift
public protocol VersionLoader: Sendable {
    func loadVersionNumber() async throws -> VersionNumber
}
```

### Command-Line Tools
Import `NnVersionKit` and run the check with `VersionChecker`. Command-line tools normally have no `Info.plist`, so supply the installed version yourself with `StaticVersionLoader`.

```swift
import NnVersionKit

let result = try await VersionChecker.check(
    device: StaticVersionLoader(versionString: "1.2.0"),
    online: HomebrewVersionLoader(tap: "owner/tools", package: .formula("mytool"))
)

if result.status != .upToDate {
    print("Version \(result.onlineVersion.stringFormat) is available. Run: brew upgrade mytool")
}
```

With the Homebrew loader, the command waits for the lookup. `VersionChecker` loads the installed version first and propagates errors from either loader. To suggest updating after ordinary commands, use `BackgroundVersionChecker`.

#### Suggesting an update without waiting
`BackgroundVersionChecker` looks up the latest version in the background and saves the result for later commands. Call `refreshIfNeeded()` when a command starts and `claimUpdateNotice()` when it ends:

```swift
import Foundation
import NnVersionKit

let updateChecker = BackgroundVersionChecker(
    installedVersion: "1.2.0",
    online: HomebrewVersionLoader(tap: "owner/tools", package: .formula("mytool")),
    cacheName: "mytool"
)

updateChecker.refreshIfNeeded()

// Run the command here.

if isatty(STDERR_FILENO) == 1, let latest = updateChecker.claimUpdateNotice() {
    let notice = "Version \(latest.stringFormat) is available. Run: brew upgrade mytool\n"
    FileHandle.standardError.write(Data(notice.utf8))
}
```

- By default, a saved result suppresses refreshes for 24 hours, and a claimed notice suppresses further notices for 24 hours. Pass `interval` in seconds to change both.
- By default, any newer version gives a notice. Pass `policy` to choose which releases do, as shown below.
- Claiming a notice uses it up, so claim one only when someone will see it. The `isatty` check limits notices to commands whose standard error goes to a terminal.
- A command never waits for the lookup. If the command ends first, the lookup is cut off and the next command tries again, so someone who only runs very quick commands may see the notice late or never.
- A failed refresh preserves the last saved result, which can still provide a notice. Pass `debugEnabled: true` to see why a refresh failed.
- Results are saved in the user's Caches folder, at `NnVersionKit/<cacheName>.json`. Give each tool its own `cacheName`.

To skip notices for patch releases, pass a `VersionUpdatePolicy`:

```swift
let updateChecker = BackgroundVersionChecker(
    installedVersion: "1.2.0",
    online: HomebrewVersionLoader(tap: "owner/tools", package: .formula("mytool")),
    cacheName: "mytool",
    policy: .minor(allowedPreviousVersions: 0)
)
```

| Policy | Gives a notice for |
|---|---|
| `.patch(allowedPreviousVersions: 0)` (default) | Any newer version |
| `.minor(allowedPreviousVersions: 0)` | Major and minor releases |
| `.majorOnly` | Major releases only |

Here the policy only decides when to offer a notice. It never forces an update. A release the policy ignores doesn't use up the notice.

### Homebrew Versions
`HomebrewVersionLoader` reads the latest version from a public Homebrew tap. Homebrew doesn't need to be installed. Apps can pass it to the view modifier in place of the App Store lookup:

```swift
import NnVersionKitUI

var body: some View {
    ContentView()
        .checkingAppVersion(
            bundle: .main,
            onlineVersionLoader: HomebrewVersionLoader(tap: "owner/tools", package: .cask("myapp"))
        ) {
            Text("Please update the app!")
        }
}
```

- Pass the public GitHub tap as `owner/name`. For example, `owner/tools` maps to `owner/homebrew-tools`.
- On the default branch, the loader reads `Casks/<name>.rb` for a cask or `Formula/<name>.rb` for a formula. The file must declare a numeric version with a line such as `version "1.2.3"`.
- An invalid tap name throws `HomebrewVersionError.invalidTap`. A response without a matching version line throws `HomebrewVersionError.versionNotFound`. Network errors pass through unchanged.

### Comparing Version Numbers Manually
For full control over each step, you can use a default `VersionLoader` combined with `VersionNumberHandler` to compare versions manually.

```swift
let deviceVersionLoader = DeviceBundleVersionLoader(bundle: .main)
let onlineVersionLoader = AppStoreVersionLoader(bundleId: Bundle.main.bundleIdentifier)

let deviceVersion = try await deviceVersionLoader.loadVersionNumber()
let onlineVersion = try await onlineVersionLoader.loadVersionNumber()
let updateRequired = VersionNumberHandler.versionUpdateIsRequired(deviceVersion: deviceVersion, onlineVersion: onlineVersion, policy: .majorOnly)

print("version update required:", updateRequired)
```

### UI Testing
To drive the update UI deterministically in UI tests, seed the device and/or online version through the launch environment. Opt in with `enableUITestSeeding` on the bundle modifier:

```swift
ContentView()
    .checkingAppVersion(bundle: .main, updatePolicy: .majorOnly, enableUITestSeeding: true) {
        Text("Please update the app!")
    }
```

In the UI test, import `NnVersionKit` and set the seeded versions before launching. The helper only sets its own keys, so it is safe to **merge** alongside any other launch-environment seeding you do:

```swift
app.launchEnvironment.merge(
    NnVersionKitEnvironment.seedValues(device: "1.0.0", online: "2.0.0")
) { _, new in new }
app.launch()
```

With `device 1.0.0 / online 2.0.0` the forced update view appears; `1.0.0 / 1.5.0` under a tolerant policy exercises the `.updateAvailable` path instead. Either version may be omitted to leave the real loader (bundle or App Store) in place. For non-test sources where the version is already known, `StaticVersionLoader(version:)` can be passed to the two-loader overload directly.

### Debug Logging
Version checks are completely silent by default — nothing is printed to the console. Pass `debugEnabled: true` to print detailed version check information, useful for troubleshooting why an update prompt is (or isn't) appearing.

```swift
var body: some View {
    ContentView()
        .checkingAppVersion(bundle: .main, debugEnabled: true) {
            Text("Please update the app!")
        }
}
```

Console output when enabled:

```
[NnVersionKit] Starting version check (policy: majorOnly)
[NnVersionKit] Device version string from bundle: 1.2.3
[NnVersionKit] Parsed version string '1.2.3' into 1.2.3
[NnVersionKit] Loaded device version: 1.2.3
[NnVersionKit] Fetching App Store version from https://itunes.apple.com/lookup?bundleId=com.example.app
[NnVersionKit] Received 4821 bytes from App Store lookup
[NnVersionKit] App Store version string: 2.0.0
[NnVersionKit] Parsed version string '2.0.0' into 2.0.0
[NnVersionKit] Loaded online version: 2.0.0
[NnVersionKit] Comparing device 1.2.3 to online 2.0.0 under policy majorOnly (update required: true)
[NnVersionKit] Version status for device 1.2.3 vs online 2.0.0 under policy majorOnly: updateRequired
[NnVersionKit] Version status: updateRequired
```

Failure paths are logged as well (invalid bundle ID, missing `Info.plist` version, unparseable responses). Errors are always delivered to your `onError` handler regardless of the debug setting.

The same flag is available when constructing loaders directly:

```swift
let deviceVersionLoader = DeviceBundleVersionLoader(bundle: .main, debugEnabled: true)
let onlineVersionLoader = AppStoreVersionLoader(bundleId: Bundle.main.bundleIdentifier, debugEnabled: true)
```

## Claude Code Skill

An API reference skill for [Claude Code](https://claude.com/claude-code) ships from this repo at
`Skills/nn-version-kit/`, so the documentation changes in the same PR as the API it describes.

```
/plugin marketplace add nikolainobadi/nn-skills-marketplace
```

Then install `nn-version-kit@nn-skills-marketplace`. The marketplace entry is pinned to a release tag, so the
skill you get always matches a shipped version.

## Contributing

Feel free to [open an issue](https://github.com/nikolainobadi/NnVersionKit/issues) if you have any suggestions or feedback.

For larger changes, consider opening a discussion first.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
