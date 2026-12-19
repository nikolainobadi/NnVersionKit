import Foundation

/// The outcome of the last successful background check, and when the user was last told about an update.
struct SavedVersionCheck: Codable, Equatable, Sendable {
    /// The latest version found, in `major.minor.patch` format.
    var latestVersion: String

    /// When the latest version was looked up.
    var checkDate: Date

    /// When an update notice was last claimed, or `nil` if none has been.
    var lastNoticeDate: Date?
}

/// Keeps the last background check between runs of a tool.
protocol VersionCheckStorage: Sendable {
    /// Loads the saved check, or returns `nil` if there isn't a usable one.
    func load() -> SavedVersionCheck?

    /// Replaces the saved check.
    func save(_ check: SavedVersionCheck) throws
}

/// Keeps the last background check in a JSON file.
struct FileVersionCheckStorage {
    private let fileURL: URL
    private let debugEnabled: Bool

    /// Creates a new instance of `FileVersionCheckStorage`.
    ///
    /// - Parameters:
    ///   - cacheName: The file's name, without an extension. Any `/` is replaced, so it can't point to another folder.
    ///   - folder: The folder holding the file. It is created on the first save.
    ///   - debugEnabled: When `true`, prints why a saved file couldn't be used. Nothing is printed when `false`.
    init(cacheName: String, folder: URL = Self.defaultFolder, debugEnabled: Bool = false) {
        let fileName = cacheName.replacingOccurrences(of: "/", with: "-")

        self.fileURL = folder.appending(path: "\(fileName).json", directoryHint: .notDirectory)
        self.debugEnabled = debugEnabled
    }
}

// MARK: - Default Folder
extension FileVersionCheckStorage {
    /// The `NnVersionKit` folder inside the user's Caches folder.
    static var defaultFolder: URL {
        return .cachesDirectory.appending(path: "NnVersionKit", directoryHint: .isDirectory)
    }
}

// MARK: - VersionCheckStorage
extension FileVersionCheckStorage: VersionCheckStorage {
    /// Loads the saved check. A missing or corrupt file counts as no saved check.
    func load() -> SavedVersionCheck? {
        do {
            return try JSONDecoder().decode(SavedVersionCheck.self, from: Data(contentsOf: fileURL))
        } catch {
            VersionKitLogger.log("No usable saved check at \(fileURL.path()): \(error)", isEnabled: debugEnabled)
            return nil
        }
    }

    /// Writes the check atomically, so a process that exits midway can't leave a partial file.
    func save(_ check: SavedVersionCheck) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(check).write(to: fileURL, options: .atomic)
    }
}
