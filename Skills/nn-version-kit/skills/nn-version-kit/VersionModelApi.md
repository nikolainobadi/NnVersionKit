# VersionModel API

Version values, update policies, errors, the parsing/comparison utility, and the UI-free checks. Everything here is in `NnVersionKit`, which doesn't import SwiftUI.

---

## Struct: VersionNumber

Value type representing a three-component semantic version.

```swift
public struct VersionNumber: Equatable, Comparable, Sendable, Identifiable
```

`Comparable` orders versions lexicographically by major, then minor, then patch, so `device < online` is a holistic "is the device behind" check. `Identifiable` (`id` is `stringFormat`) lets a version drive `.sheet(item:)` / `.fullScreenCover(item:)` when a client presents the update UI itself.

### Initialization

| Initializer | Description |
|-------------|-------------|
| `init(majorNum: Int, minorNum: Int, patchNum: Int)` | Creates a version from its three components. |

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `majorNum` | `Int` | The major version component. |
| `minorNum` | `Int` | The minor version component. |
| `patchNum` | `Int` | The patch version component. |
| `stringFormat` | `String` | Computed. Always `"major.minor.patch"` (e.g. `"1.2.0"`), even when components are zero. |

### Usage Example

```swift
let device = VersionNumber(majorNum: 1, minorNum: 0, patchNum: 0)
let online = VersionNumber(majorNum: 2, minorNum: 0, patchNum: 0)
print(online.stringFormat) // "2.0.0"
```

---

## Enum: VersionUpdatePolicy

Determines how far behind the latest version a device may fall before an update is forced. A new **major** version always forces an update under every policy; sub-level cases additionally tolerate a window of recent releases.

`BackgroundVersionChecker` uses the same rules to decide when to offer an update notice. It never forces an update.

```swift
public enum VersionUpdatePolicy: Sendable, Equatable
```

### Cases

| Case | Associated Values | Description |
|------|-------------------|-------------|
| `majorOnly` | — | **Default for `VersionChecker` and the view modifiers.** Only a new major version forces an update. Any number of minor/patch releases behind is allowed. |
| `minor` | `allowedPreviousVersions: Int` | Forces on a new major, or when the device is more than `allowedPreviousVersions` minor releases behind the latest. Patch differences are ignored. |
| `patch` | `allowedPreviousVersions: Int` | Forces on a new major, on any new minor, or when the device is more than `allowedPreviousVersions` patch releases behind the latest within the same minor. |

`allowedPreviousVersions: 0` requires the latest version at that level. Negative values are treated as `0`.

### Usage Example

```swift
// Latest is 4.35.0. Tolerate the 4 most recent minors (4.31.0–4.35.0);
// force an update on 4.30.x or older, and on any new major.
let policy: VersionUpdatePolicy = .minor(allowedPreviousVersions: 4)
// VersionChecker and the view modifiers default to .majorOnly.
// BackgroundVersionChecker defaults to .patch(allowedPreviousVersions: 0).
```

---

## Enum: VersionUpdateStatus

The outcome of classifying the device version against the latest online version under a policy. Use it to distinguish a forced update from a softer "update available" nudge.

```swift
public enum VersionUpdateStatus: Sendable, Equatable
```

### Cases

| Case | Description |
|------|-------------|
| `upToDate` | Device is on the latest version or ahead of it. No update available. |
| `updateAvailable` | Device is behind, but the policy does not force an update. Surface a non-blocking prompt. |
| `updateRequired` | The policy forces an update (too far behind, or a full major behind). |

Delivered through the `onStatus` callback on the `checkingAppVersion` view modifiers in `NnVersionKitUI`, available as `result.status` after calling `VersionChecker.check(...)`, or computed directly with `VersionNumberHandler.versionStatus(...)`.

The callback type is the public `VersionStatusHandler` typealias:

```swift
public typealias VersionStatusHandler = (VersionUpdateStatus, VersionNumber) -> Void
```

---

## Enum: VersionKitError

Errors thrown by the package, except `HomebrewVersionError` (see `VersionLoaderApi.md`).

```swift
public enum VersionKitError: Error
```

### Cases

| Case | Associated Values | Description |
|------|-------------------|-------------|
| `missingNumber` | — | A version string contained a non-numeric segment (thrown by `VersionNumberHandler.makeNumber`). |
| `invalidBundleId` | — | Bundle ID was nil or the iTunes Lookup URL could not be built (`AppStoreVersionLoader`). |
| `missingDeviceVersionString` | — | Info.plist key absent/non-String (`DeviceBundleVersionLoader`), or the App Store JSON response didn't match the expected shape (`AppStoreVersionLoader`). |
| `unableToFetchVersionFromAppStore` | — | Declared but not thrown by the built-in loaders — available for custom `VersionLoader` conformers. Network failures from the App Store loader propagate as raw `URLSession` errors instead. |

### Usage Example

```swift
do {
    let version = try await loader.loadVersionNumber()
} catch VersionKitError.missingDeviceVersionString {
    // Info.plist or App Store response missing version data
} catch {
    // network or other errors, unwrapped
}
```

---

## Enum: VersionChecker

Runs a version check without any UI, for command-line tools and custom update flows. The SwiftUI modifiers use it too.

```swift
public enum VersionChecker {
    public static func check(
        device: any VersionLoader,
        online: any VersionLoader,
        policy: VersionUpdatePolicy = .majorOnly,
        debugEnabled: Bool = false
    ) async throws -> VersionCheckResult
}

public struct VersionCheckResult: Sendable, Equatable {
    public let status: VersionUpdateStatus
    public let deviceVersion: VersionNumber
    public let onlineVersion: VersionNumber
    public init(status: VersionUpdateStatus, deviceVersion: VersionNumber, onlineVersion: VersionNumber)
}
```

The device version loads first; if it fails, the online version is never requested. Errors from either loader are rethrown unwrapped.

### Usage Example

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

- CLI tools normally have no Info.plist, so use `StaticVersionLoader` for the installed version rather than `DeviceBundleVersionLoader`.
- Nothing is cached, and the caller waits for the lookup. To show an update notice after ordinary commands, use `BackgroundVersionChecker`.

---

## Class: BackgroundVersionChecker

Checks for a newer version in the background so a command-line tool can suggest updating without waiting for the network. A `VersionUpdatePolicy` decides which releases give a notice. By default, any newer version does. The CLI displays the notice, and `debugEnabled` controls diagnostic logging.

```swift
public final class BackgroundVersionChecker: Sendable {
    public convenience init(installedVersion: String, online: any VersionLoader, cacheName: String, policy: VersionUpdatePolicy = .patch(allowedPreviousVersions: 0), interval: TimeInterval = 86_400, debugEnabled: Bool = false)

    public func refreshIfNeeded()
    public func claimUpdateNotice() -> VersionNumber?
}
```

| Parameter | Description |
|-----------|-------------|
| `installedVersion` | The version of the running tool. If it can't be parsed, there is never a notice. |
| `online` | Loader for the latest available version. |
| `cacheName` | A name unique to the tool, used for its results file. Any `/` is replaced with `-`. |
| `policy` | Which releases give a notice, based on how far behind the installed version is. Nothing is forced. Defaults to `.patch(allowedPreviousVersions: 0)`, which gives a notice for any newer version. Use `.minor(allowedPreviousVersions: 0)` to skip patches, or `.majorOnly` for major releases only. |
| `interval` | The least number of seconds between checks, and between notices. Defaults to one day. |
| `debugEnabled` | Prints why there was no check or notice. |

| Method | Description |
|--------|-------------|
| `refreshIfNeeded()` | Starts a check if one is due, and returns without waiting for it. |
| `claimUpdateNotice()` | Returns the latest version if the user should be told about it now, and records that they were. Otherwise returns `nil`. Never waits for the network. |

### Usage Example

Use `.minor(allowedPreviousVersions: 0)` to notify CLI users about newer minor and major versions. With `1.2.0` installed, a cached `1.2.1` is skipped and a cached `1.3.0` is eligible once a notice is due. Omit `policy` to include patch releases.

```swift
import Foundation
import NnVersionKit

let updateChecker = BackgroundVersionChecker(
    installedVersion: "1.2.0",
    online: HomebrewVersionLoader(tap: "owner/tools", package: .formula("mytool")),
    cacheName: "mytool",
    policy: .minor(allowedPreviousVersions: 0)
)

updateChecker.refreshIfNeeded()

// Run the command here.

if isatty(STDERR_FILENO) == 1, let latest = updateChecker.claimUpdateNotice() {
    let notice = "Version \(latest.stringFormat) is available. Run: brew upgrade mytool\n"
    FileHandle.standardError.write(Data(notice.utf8))
}
```

### Behavior

- **When a check is due:** there is no saved result, the saved one is at least `interval` old, or its date is in the future because the clock changed. Nothing starts while the same instance is already checking.
- **Notice eligibility:** `claimUpdateNotice()` applies the policy to the cached version. A release the policy skips leaves the last notice date intact. Refreshes still follow `interval`.
- **Notice timing:** a saved claim suppresses notices on subsequent runs for `interval`, even if a newer version comes out meanwhile. A claim dated in the future counts as due. Claim only when about to show the notice. The `isatty` check keeps scripts from consuming it.
- **Concurrent invocations:** the lock applies to a single checker instance. Overlapping CLI processes using the same cache can both claim a notice.
- **Upgrading stops the notice:** the installed version is compared when the notice is claimed, not when the check runs.
- **Where results are saved:** `NnVersionKit/<cacheName>.json` in the user's Caches folder. If a claim can't be saved, there is no notice, because it would otherwise appear after every command.
- **Only successful checks are saved:** a check that fails, or is cut off when the process exits, leaves the saved result alone, and the next command tries again.
- **Quick commands:** a claim reads the saved result even while a refresh is running. With an empty cache, there is no notice until a lookup finishes and saves a result. If every command exits before that happens, there may never be a notice.
- **Failures:** a failed refresh can still leave an older cached version eligible for a notice. A claim returns `nil` if the cache is unusable, a version fails to parse, or the claim cannot be saved. Use `debugEnabled: true` for diagnostics.

---

## Enum: VersionNumberHandler

Namespace enum providing static parsing and comparison utilities. The built-in loaders delegate their parsing here.

```swift
public enum VersionNumberHandler
```

### Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `static makeNumber(from versionString: String, debugEnabled: Bool = false) throws` | `VersionNumber` | Parses a dot-separated version string into a `VersionNumber`. |
| `static versionUpdateIsRequired(deviceVersion: VersionNumber, onlineVersion: VersionNumber, policy: VersionUpdatePolicy, debugEnabled: Bool = false)` | `Bool` | Returns whether the online version requires an update under the given `VersionUpdatePolicy`. |
| `static versionStatus(deviceVersion: VersionNumber, onlineVersion: VersionNumber, policy: VersionUpdatePolicy, debugEnabled: Bool = false)` | `VersionUpdateStatus` | Classifies the device as `upToDate`, `updateAvailable` (behind but allowed), or `updateRequired`. |

### Usage Example

```swift
let device = try VersionNumberHandler.makeNumber(from: "1.2.3")
let online = try VersionNumberHandler.makeNumber(from: "1.4.0")

let updateRequired = VersionNumberHandler.versionUpdateIsRequired(
    deviceVersion: device,
    onlineVersion: online,
    policy: .minor(allowedPreviousVersions: 1)
) // true — device minor 2 is below the floor (4 - 1 = 3)
```

### Parsing Format

`makeNumber(from:)` splits on `"."` and converts each segment with `Int()`:

- **Partial strings are valid** — missing positions fill with zero: `"5"` → `5.0.0`, `"1.2"` → `1.2.0`.
- **No whitespace trimming** — `" 2"` or `"2 "` fails `Int()` conversion and throws `.missingNumber`.
- Any non-numeric segment (e.g. `"1.beta.3"`) throws `VersionKitError.missingNumber`.

### Comparison Logic

`versionUpdateIsRequired` evaluates the device against the latest online version under the chosen `VersionUpdatePolicy`. A new **major** always forces an update, and a device that is **ahead** never forces one.

| Policy | Returns true when |
|:-------|:------------------|
| `.majorOnly` | online major is higher (minor/patch ignored) |
| `.minor(N)` | online major is higher, **or** same major and `deviceMinor < onlineMinor − max(0, N)` (patch ignored) |
| `.patch(N)` | online major is higher, **or** same major and online minor is higher, **or** same major+minor and `devicePatch < onlinePatch − max(0, N)` |

- **Floor semantics:** `floor = latest − max(0, allowedPreviousVersions)` at the policy's level. The device forces an update only when it sits **below** the floor. A floor of `0` means "must be on the latest"; if the window exceeds available history (`floor ≤ 0`), no version is below it, so nothing forces.
- **Major dominance:** being a full major behind is outside any window — it always forces, even under `.minor`/`.patch`.
- **`.patch` has no minor tolerance:** any new minor forces, because patch numbers reset per minor (the N-patch window only counts within the same `major.minor`).
- **Device ahead never forces:** a higher device major/minor/patch resolves to `false` in every branch.

Worked example: latest `4.35.0` with `.minor(allowedPreviousVersions: 4)` → floor `31` → supported range `4.31.0`–`4.35.0`; a device on `4.30.x` or older forces an update.

---

## Best Practices

- **Parse with `VersionNumberHandler.makeNumber`** rather than splitting strings yourself — you get the same semantics (and errors) as the built-in loaders.
- **Pick the policy deliberately** — `.majorOnly` (the default for `VersionChecker` and the view modifiers) prompts only on major releases; `.minor`/`.patch` tighten the window the more you lower `allowedPreviousVersions`, down to `0` ("must be on the latest" at that level). `BackgroundVersionChecker` defaults to `.patch(allowedPreviousVersions: 0)` instead, so every newer version gives a notice.
- **A new major always forces, device-ahead never forces** — the policy handles both directions, so a lower online major can never trigger a false update.
- **Partial version strings are normal** — App Store versions like `"2.1"` parse fine (`2.1.0`); don't pre-validate component count.
- **`debugEnabled` prints to stdout** with the `[NnVersionKit]` prefix via `print` — no os_log, no levels; keep it off in release builds.
