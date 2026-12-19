/// The outcome of a version check, along with the two versions that were compared.
public struct VersionCheckResult: Sendable, Equatable {
    /// Where the device version sits relative to the online version under the policy.
    public let status: VersionUpdateStatus

    /// The version currently installed.
    public let deviceVersion: VersionNumber

    /// The latest version available online.
    public let onlineVersion: VersionNumber

    /// Creates a new `VersionCheckResult` instance with the provided values.
    ///
    /// - Parameters:
    ///   - status: The resolved update status.
    ///   - deviceVersion: The version currently installed.
    ///   - onlineVersion: The latest version available online.
    public init(status: VersionUpdateStatus, deviceVersion: VersionNumber, onlineVersion: VersionNumber) {
        self.status = status
        self.deviceVersion = deviceVersion
        self.onlineVersion = onlineVersion
    }
}
