/// Errors thrown by `HomebrewVersionLoader`.
public enum HomebrewVersionError: Error {
    /// The tap is not in `owner/name` form.
    case invalidTap

    /// The package's file is missing from the tap, or has no `version "x.y.z"` line.
    case versionNotFound
}
