/// Package-only helper for printing debug messages to the console.
package enum VersionKitLogger {
    /// Prints a message to the console when debug logging is enabled.
    ///
    /// - Parameters:
    ///   - message: The message to print.
    ///   - isEnabled: When `false`, nothing is printed.
    package static func log(_ message: String, isEnabled: Bool) {
        if isEnabled {
            print("[NnVersionKit] \(message)")
        }
    }
}
