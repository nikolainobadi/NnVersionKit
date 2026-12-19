import Foundation
import os

/// Checks for a newer version in the background, so a command-line tool can suggest updating without making a command wait.
///
/// Call `refreshIfNeeded()` when a command starts and `claimUpdateNotice()` when it ends. Results are saved
/// between runs, so a check that finishes too late for one command is used by the next. A check that is cut off
/// when the process exits is tried again next time.
///
/// Errors are never reported to the caller. Any failure means there is no notice.
public final class BackgroundVersionChecker: Sendable {
    private let installedVersion: String
    private let online: any VersionLoader
    private let policy: VersionUpdatePolicy
    private let interval: TimeInterval
    private let debugEnabled: Bool
    private let storage: any VersionCheckStorage
    private let currentDate: @Sendable () -> Date

    /// Whether a check is running. The lock also guards every use of `storage`, and is never held during a lookup.
    private let isChecking = OSAllocatedUnfairLock(initialState: false)

    /// Creates a new instance of `BackgroundVersionChecker`.
    ///
    /// - Parameters:
    ///   - installedVersion: The version of the running tool.
    ///   - online: Loader for retrieving the latest available version.
    ///   - policy: How far behind the latest version the tool must be before there is a notice.
    ///   - interval: The least number of seconds between checks, and between notices.
    ///   - debugEnabled: When `true`, prints version check details to the console. Nothing is printed when `false`.
    ///   - storage: Where results are kept between runs.
    ///   - currentDate: Returns the current date.
    init(
        installedVersion: String,
        online: any VersionLoader,
        policy: VersionUpdatePolicy,
        interval: TimeInterval,
        debugEnabled: Bool,
        storage: any VersionCheckStorage,
        currentDate: @escaping @Sendable () -> Date
    ) {
        self.installedVersion = installedVersion
        self.online = online
        self.policy = policy
        self.interval = interval
        self.debugEnabled = debugEnabled
        self.storage = storage
        self.currentDate = currentDate
    }
}

// MARK: - Init
public extension BackgroundVersionChecker {
    /// Creates a new instance of `BackgroundVersionChecker`.
    ///
    /// Results are saved to `NnVersionKit/<cacheName>.json` in the user's Caches folder.
    ///
    /// - Parameters:
    ///   - installedVersion: The version of the running tool (e.g. `"1.2.3"`). If it can't be parsed, there is never a notice.
    ///   - online: Loader for retrieving the latest available version.
    ///   - cacheName: A name unique to the tool, used for the file its results are saved in.
    ///   - policy: Which releases give a notice, based on how far behind the installed version is. Nothing is forced.
    ///     Defaults to `.patch(allowedPreviousVersions: 0)`, which gives a notice for any newer version.
    ///   - interval: The least number of seconds between checks, and between notices. Defaults to one day.
    ///   - debugEnabled: When `true`, prints version check details to the console. Nothing is printed when `false` (default).
    convenience init(
        installedVersion: String,
        online: any VersionLoader,
        cacheName: String,
        policy: VersionUpdatePolicy = .patch(allowedPreviousVersions: 0),
        interval: TimeInterval = 86_400,
        debugEnabled: Bool = false
    ) {
        self.init(
            installedVersion: installedVersion,
            online: online,
            policy: policy,
            interval: interval,
            debugEnabled: debugEnabled,
            storage: FileVersionCheckStorage(cacheName: cacheName, debugEnabled: debugEnabled),
            currentDate: { Date() }
        )
    }
}

// MARK: - Actions
public extension BackgroundVersionChecker {
    /// Starts a check if the saved result is older than `interval`. Returns immediately.
    ///
    /// Does nothing while another check is running.
    func refreshIfNeeded() {
        startCheckIfNeeded()
    }

    /// Returns the latest version if the user should be told about it now, and records that they were.
    ///
    /// Uses the new result if a check has finished, and the saved one otherwise. Never waits for the network.
    /// Call it only when about to show the notice, because the next one isn't available until `interval` has passed.
    ///
    /// - Returns: The latest version, if the installed one is far enough behind it for the policy and no notice was
    ///            claimed within `interval`. `nil` otherwise, or if the claim can't be saved.
    func claimUpdateNotice() -> VersionNumber? {
        return isChecking.withLock { _ in
            guard var saved = storage.load() else {
                return nil
            }

            do {
                let installed = try VersionNumberHandler.makeNumber(from: installedVersion, debugEnabled: debugEnabled)
                let latest = try VersionNumberHandler.makeNumber(from: saved.latestVersion, debugEnabled: debugEnabled)
                let now = currentDate()

                guard VersionNumberHandler.versionUpdateIsRequired(
                    deviceVersion: installed,
                    onlineVersion: latest,
                    policy: policy,
                    debugEnabled: debugEnabled
                ) else {
                    log("No notice: the policy doesn't call for one")
                    return nil
                }

                guard isDue(since: saved.lastNoticeDate, now: now) else {
                    log("Update notice already claimed within the interval")
                    return nil
                }

                saved.lastNoticeDate = now
                try storage.save(saved)

                return latest
            } catch {
                log("Update notice unavailable: \(error)")
                return nil
            }
        }
    }
}

// MARK: - Internal Methods
extension BackgroundVersionChecker {
    /// Starts a check if one is due and none is running.
    ///
    /// The task is detached so the lookup doesn't inherit the caller's task-local values.
    ///
    /// - Returns: The running check, or `nil` if none was started.
    @discardableResult
    func startCheckIfNeeded() -> Task<Void, Never>? {
        let shouldStart = isChecking.withLock { isChecking in
            guard !isChecking, isDue(since: storage.load()?.checkDate, now: currentDate()) else {
                return false
            }

            isChecking = true
            return true
        }

        guard shouldStart else {
            log("Skipping background check: one is running or the saved result is recent")
            return nil
        }

        return Task.detached {
            await self.runCheck()
        }
    }
}

// MARK: - Private Methods
private extension BackgroundVersionChecker {
    /// Looks up the latest version and saves it. A failed lookup leaves the saved result alone.
    func runCheck() async {
        do {
            let latest = try await online.loadVersionNumber()

            log("Background check found \(latest.stringFormat)")
            finishCheck(latest: latest)
        } catch {
            log("Background check failed: \(error)")
            finishCheck(latest: nil)
        }
    }

    /// Saves the version found, keeping the last notice date, and allows another check to start.
    ///
    /// - Parameter latest: The version found, or `nil` if the lookup failed.
    func finishCheck(latest: VersionNumber?) {
        isChecking.withLock { isChecking in
            isChecking = false

            guard let latest else {
                return
            }

            do {
                try storage.save(.init(
                    latestVersion: latest.stringFormat,
                    checkDate: currentDate(),
                    lastNoticeDate: storage.load()?.lastNoticeDate
                ))
            } catch {
                log("Could not save the background check: \(error)")
            }
        }
    }

    /// Whether `interval` has passed since a saved date.
    ///
    /// - Parameters:
    ///   - date: The saved date, or `nil` if there is none.
    ///   - now: The current date.
    /// - Returns: `true` if there is no date, it's at least `interval` old, or it's in the future because the clock changed.
    func isDue(since date: Date?, now: Date) -> Bool {
        guard let date else {
            return true
        }

        return date > now || now.timeIntervalSince(date) >= interval
    }

    /// Prints a message to the console when debug logging is enabled.
    ///
    /// - Parameter message: The message to print.
    func log(_ message: String) {
        VersionKitLogger.log(message, isEnabled: debugEnabled)
    }
}
