/// Runs a version check without any UI, for command-line tools and custom update flows.
public enum VersionChecker {
    /// Loads the device and online versions, then classifies them under an update policy.
    ///
    /// The device version loads first. If it fails, the online version is never requested.
    ///
    /// - Parameters:
    ///   - device: Loader for retrieving the installed version.
    ///   - online: Loader for retrieving the latest available version.
    ///   - policy: How far behind the latest version the device may fall before an update is forced. Defaults to `.majorOnly`.
    ///   - debugEnabled: When `true`, prints version check details to the console. Nothing is printed when `false` (default).
    /// - Returns: A `VersionCheckResult` holding the resolved status and both versions.
    /// - Throws: Any error thrown by either loader, unwrapped.
    public static func check(
        device: any VersionLoader,
        online: any VersionLoader,
        policy: VersionUpdatePolicy = .majorOnly,
        debugEnabled: Bool = false
    ) async throws -> VersionCheckResult {
        VersionKitLogger.log("Starting version check (policy: \(policy))", isEnabled: debugEnabled)
        let deviceVersion = try await device.loadVersionNumber()
        VersionKitLogger.log("Loaded device version: \(deviceVersion.stringFormat)", isEnabled: debugEnabled)
        let onlineVersion = try await online.loadVersionNumber()
        VersionKitLogger.log("Loaded online version: \(onlineVersion.stringFormat)", isEnabled: debugEnabled)

        let status = VersionNumberHandler.versionStatus(
            deviceVersion: deviceVersion,
            onlineVersion: onlineVersion,
            policy: policy,
            debugEnabled: debugEnabled
        )
        VersionKitLogger.log("Version status: \(status)", isEnabled: debugEnabled)

        return .init(status: status, deviceVersion: deviceVersion, onlineVersion: onlineVersion)
    }
}
