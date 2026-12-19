import Testing
import Foundation
@testable import NnVersionKit

struct FileVersionCheckStorageTests {
    @Test(arguments: [nil, Date(timeIntervalSinceReferenceDate: 700_000_000.25)])
    func `Saved check loads back unchanged`(lastNoticeDate: Date?) throws {
        let (sut, folder) = makeSUT()
        defer { removeFolder(folder) }
        let check = makeCheck(lastNoticeDate: lastNoticeDate)

        try sut.save(check)

        let loaded = try #require(sut.load())
        #expect(loaded == check)
    }

    @Test
    func `Saving again replaces the previous check`() throws {
        let (sut, folder) = makeSUT()
        defer { removeFolder(folder) }
        let newCheck = makeCheck(latestVersion: "2.0.0")

        try sut.save(makeCheck(latestVersion: "1.0.0"))
        try sut.save(newCheck)

        let loaded = try #require(sut.load())
        #expect(loaded == newCheck)
    }

    @Test
    func `Nothing loads before the first save`() {
        let sut = makeSUT().sut

        #expect(sut.load() == nil)
    }

    @Test(arguments: ["", "not json", "{\"latestVersion\":\"1.0.0\"}"])
    func `Corrupt file loads as nothing`(contents: String) throws {
        let (sut, folder) = makeSUT(cacheName: "tool")
        defer { removeFolder(folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: folder.appending(path: "tool.json"))

        #expect(sut.load() == nil)
    }
}

// MARK: - File Location
extension FileVersionCheckStorageTests {
    @Test
    func `First save creates the missing folder`() throws {
        let (sut, folder) = makeSUT(cacheName: "tool")
        defer { removeFolder(folder) }

        try sut.save(makeCheck())

        #expect(try fileNames(in: folder) == ["tool.json"])
    }

    @Test(arguments: ["../tool", "/tool", "nested/tool", "../../tool"])
    func `Name containing slashes stays inside the folder`(cacheName: String) throws {
        let (sut, folder) = makeSUT(cacheName: cacheName)
        defer { removeFolder(folder) }

        try sut.save(makeCheck())

        #expect(try fileNames(in: folder) == [cacheName.replacingOccurrences(of: "/", with: "-") + ".json"])
    }
}

// MARK: - Helpers
private extension FileVersionCheckStorageTests {
    func makeCheck(latestVersion: String = "1.2.3", lastNoticeDate: Date? = nil) -> SavedVersionCheck {
        return .init(
            latestVersion: latestVersion,
            checkDate: Date(timeIntervalSinceReferenceDate: 800_000_000.5),
            lastNoticeDate: lastNoticeDate
        )
    }

    func fileNames(in folder: URL) throws -> [String] {
        return try FileManager.default.contentsOfDirectory(atPath: folder.path())
    }

    func removeFolder(_ folder: URL) {
        try? FileManager.default.removeItem(at: folder)
    }
}

// MARK: - SUT
private extension FileVersionCheckStorageTests {
    func makeSUT(cacheName: String = "tool") -> (sut: FileVersionCheckStorage, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "NnVersionKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)

        return (.init(cacheName: cacheName, folder: folder), folder)
    }
}
