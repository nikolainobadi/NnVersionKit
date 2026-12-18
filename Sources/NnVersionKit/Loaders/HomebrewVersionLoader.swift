import Foundation

/// A version loader that retrieves the latest version of a package from a public Homebrew tap on GitHub.
///
/// Reads the cask or formula file directly over HTTP, so Homebrew doesn't need to be installed. The file
/// must declare its version with a `version "x.y.z"` line. Private taps are not supported.
public struct HomebrewVersionLoader {
    private let tap: String
    private let package: HomebrewPackage
    private let debugEnabled: Bool
    private let service: NetworkService

    /// Creates a new instance of `HomebrewVersionLoader`.
    ///
    /// - Parameters:
    ///   - tap: The tap in `owner/name` form, as passed to `brew tap`.
    ///   - package: The cask or formula to look up.
    ///   - debugEnabled: When `true`, prints version loading details to the console. Nothing is printed when `false`.
    ///   - service: The network service used to fetch the package's file.
    init(tap: String, package: HomebrewPackage, debugEnabled: Bool = false, service: NetworkService) {
        self.tap = tap
        self.package = package
        self.debugEnabled = debugEnabled
        self.service = service
    }
}


// MARK: - Init
public extension HomebrewVersionLoader {
    /// Creates a new instance of `HomebrewVersionLoader`.
    ///
    /// - Parameters:
    ///   - tap: The tap in `owner/name` form, as passed to `brew tap` (e.g. `"nikolainobadi/nn"` for the `homebrew-nn` repository).
    ///   - package: The cask or formula to look up.
    ///   - timeout: How many seconds the request may wait for data before it fails. Defaults to `5`.
    ///   - debugEnabled: When `true`, prints version loading details to the console. Nothing is printed when `false` (default).
    init(tap: String, package: HomebrewPackage, timeout: TimeInterval = 5, debugEnabled: Bool = false) {
        self.init(tap: tap, package: package, debugEnabled: debugEnabled, service: URLSessionNetworkService(timeout: timeout))
    }
}


// MARK: - VersionLoader
extension HomebrewVersionLoader: VersionLoader {
    /// Loads the version number declared in the package's cask or formula file.
    ///
    /// - Returns: The version number found in the tap.
    /// - Throws: `HomebrewVersionError.invalidTap` if the tap is not in `owner/name` form.
    ///           `HomebrewVersionError.versionNotFound` if the file is missing or has no version line.
    ///           `VersionKitError.missingNumber` if the version contains a non-numeric segment.
    ///           Network errors are passed through unchanged.
    public func loadVersionNumber() async throws -> VersionNumber {
        let url = try makeURL()

        log("Fetching Homebrew version from \(url.absoluteString)")
        let data = try await service.fetchData(from: url)
        log("Received \(data.count) bytes from Homebrew tap")

        let contents = String(decoding: data, as: UTF8.self)

        guard let match = contents.firstMatch(of: /(?m)^[ \t]*version[ \t]+"([^"]+)"/) else {
            log("No version line found in Homebrew tap response")
            throw HomebrewVersionError.versionNotFound
        }

        let versionString = String(match.1)

        log("Homebrew version string: \(versionString)")
        return try VersionNumberHandler.makeNumber(from: versionString, debugEnabled: debugEnabled)
    }
}


// MARK: - Private Methods
private extension HomebrewVersionLoader {
    /// Builds the URL of the package's file on the tap's default branch.
    ///
    /// - Returns: The raw GitHub URL of the cask or formula file.
    /// - Throws: `HomebrewVersionError.invalidTap` if the tap is not in `owner/name` form.
    ///           `HomebrewVersionError.versionNotFound` if the package name can't form a URL.
    func makeURL() throws -> URL {
        guard let match = tap.wholeMatch(of: /([A-Za-z0-9-]+)\/([A-Za-z0-9._-]+)/) else {
            log("Invalid tap '\(tap)', expected 'owner/name'")
            throw HomebrewVersionError.invalidTap
        }

        guard let url = URL(string: "https://raw.githubusercontent.com/\(match.1)/homebrew-\(match.2)/HEAD/\(packagePath)") else {
            log("Could not build a URL for \(packagePath)")
            throw HomebrewVersionError.versionNotFound
        }

        return url
    }

    /// The path of the package's file within the tap repository.
    var packagePath: String {
        switch package {
        case .cask(let name):
            return "Casks/\(name).rb"
        case .formula(let name):
            return "Formula/\(name).rb"
        }
    }

    /// Prints a message to the console when debug logging is enabled.
    ///
    /// - Parameter message: The message to print.
    func log(_ message: String) {
        VersionKitLogger.log(message, isEnabled: debugEnabled)
    }
}
