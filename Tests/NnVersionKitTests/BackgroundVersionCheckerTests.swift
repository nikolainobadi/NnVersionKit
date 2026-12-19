import Testing
import Foundation
@testable import NnVersionKit

struct BackgroundVersionCheckerTests {
    @Test
    func `Reports a newer version once the check finishes`() async throws {
        let latest = VersionNumber(majorNum: 1, minorNum: 0, patchNum: 1)
        let sut = makeSUT(installedVersion: "1.0.0", onlineVersion: latest).sut

        await sut.startCheckIfNeeded()?.value

        let notice = try #require(sut.claimUpdateNotice())
        #expect(notice == latest)
    }

    @Test(arguments: ["1.2.0", "1.2.1", "2.0.0"])
    func `Reports nothing when the installed version is the latest or newer`(installedVersion: String) async {
        let sut = makeSUT(installedVersion: installedVersion, onlineVersion: .init(majorNum: 1, minorNum: 2, patchNum: 0)).sut

        await sut.startCheckIfNeeded()?.value

        #expect(sut.claimUpdateNotice() == nil)
    }

    @Test
    func `Reports nothing when the installed version cannot be parsed`() {
        let sut = makeSUT(installedVersion: "1.0.beta", savedCheck: makeCheck()).sut

        #expect(sut.claimUpdateNotice() == nil)
    }

    @Test
    func `Reports nothing when no check has ever finished`() {
        let sut = makeSUT().sut

        #expect(sut.claimUpdateNotice() == nil)
    }
}

// MARK: - Starting Checks
extension BackgroundVersionCheckerTests {
    @Test
    func `Checks when nothing is saved`() async {
        let sut = makeSUT(savedCheck: nil).sut

        let check = sut.startCheckIfNeeded()
        await check?.value

        #expect(check != nil)
    }

    @Test(arguments: [-interval, -interval * 2, 60])
    func `Checks when the saved result is old or dated in the future`(checkOffset: TimeInterval) async throws {
        let setup = makeSUT(
            onlineVersion: .init(majorNum: 3, minorNum: 0, patchNum: 0),
            savedCheck: makeCheck(latestVersion: "2.0.0", checkDate: Self.now.addingTimeInterval(checkOffset))
        )

        await setup.sut.startCheckIfNeeded()?.value

        let saved = try #require(setup.storage.savedCheck)
        #expect(saved == makeCheck(latestVersion: "3.0.0", checkDate: Self.now))
    }

    @Test
    func `Does not check when the saved result is recent`() {
        let sut = makeSUT(savedCheck: makeCheck(checkDate: Self.now.addingTimeInterval(1 - Self.interval))).sut

        #expect(sut.startCheckIfNeeded() == nil)
    }

    @Test
    func `Reports from a recent saved result without checking`() throws {
        let sut = makeSUT(savedCheck: makeCheck(latestVersion: "2.0.0")).sut

        sut.refreshIfNeeded()

        let notice = try #require(sut.claimUpdateNotice())
        #expect(notice == VersionNumber(majorNum: 2, minorNum: 0, patchNum: 0))
    }

    @Test
    func `Asking again during a check does not start another`() async {
        let setup = makeSUT(isSuspended: true)
        let firstCheck = setup.sut.startCheckIfNeeded()

        let secondCheck = setup.sut.startCheckIfNeeded()

        #expect(secondCheck == nil)
        setup.loader.resume()
        await firstCheck?.value
    }

    @Test
    func `Caller continues while the lookup is still waiting`() {
        let setup = makeSUT(isSuspended: true)

        setup.sut.refreshIfNeeded()

        #expect(setup.storage.savedCheck == nil)
        setup.loader.resume()
    }

    @Test
    func `Reports the old saved result while a new check is still running`() async throws {
        let setup = makeSUT(
            onlineVersion: .init(majorNum: 3, minorNum: 0, patchNum: 0),
            isSuspended: true,
            savedCheck: makeCheck(latestVersion: "2.0.0", checkDate: .distantPast)
        )
        let check = setup.sut.startCheckIfNeeded()

        let notice = setup.sut.claimUpdateNotice()
        setup.loader.resume()
        await check?.value

        #expect(try #require(notice) == VersionNumber(majorNum: 2, minorNum: 0, patchNum: 0))
    }
}

// MARK: - Failed Checks
extension BackgroundVersionCheckerTests {
    @Test
    func `Failed check keeps the old saved result`() async throws {
        let oldCheck = makeCheck(checkDate: .distantPast)
        let setup = makeSUT(lookupFails: true, savedCheck: oldCheck)

        await setup.sut.startCheckIfNeeded()?.value

        let saved = try #require(setup.storage.savedCheck)
        #expect(saved == oldCheck)
    }

    @Test
    func `Failed check is tried again next time`() async {
        let sut = makeSUT(lookupFails: true).sut
        await sut.startCheckIfNeeded()?.value

        let retry = sut.startCheckIfNeeded()
        await retry?.value

        #expect(retry != nil)
    }
}

// MARK: - Notice Limit
extension BackgroundVersionCheckerTests {
    @Test
    func `Second notice within the interval is withheld`() {
        let sut = makeSUT(savedCheck: makeCheck()).sut

        #expect(sut.claimUpdateNotice() != nil)
        #expect(sut.claimUpdateNotice() == nil)
    }

    @Test
    func `Notice claimed by one command is withheld from the next`() {
        let firstCommand = makeSUT(savedCheck: makeCheck())
        #expect(firstCommand.sut.claimUpdateNotice() != nil)

        let nextCommand = makeSUT(savedCheck: firstCommand.storage.savedCheck).sut

        #expect(nextCommand.claimUpdateNotice() == nil)
    }

    @Test(arguments: [-interval, -interval * 2, 60])
    func `Notice returns once the interval passes or when its saved date is in the future`(noticeOffset: TimeInterval) {
        let sut = makeSUT(savedCheck: makeCheck(lastNoticeDate: Self.now.addingTimeInterval(noticeOffset))).sut

        #expect(sut.claimUpdateNotice() != nil)
    }

    @Test
    func `Finding no update leaves the notice unused`() throws {
        let check = makeCheck(latestVersion: "1.0.0")
        let setup = makeSUT(installedVersion: "1.0.0", savedCheck: check)

        #expect(setup.sut.claimUpdateNotice() == nil)

        let saved = try #require(setup.storage.savedCheck)
        #expect(saved == check)
    }

    @Test
    func `Claiming a notice records the date and keeps the saved check`() throws {
        let checkDate = Self.now.addingTimeInterval(-60)
        let setup = makeSUT(savedCheck: makeCheck(checkDate: checkDate))

        #expect(setup.sut.claimUpdateNotice() != nil)

        let saved = try #require(setup.storage.savedCheck)
        #expect(saved == makeCheck(checkDate: checkDate, lastNoticeDate: Self.now))
    }

    @Test
    func `Finished check keeps the last notice date`() async throws {
        let lastNoticeDate = Self.now.addingTimeInterval(-60)
        let setup = makeSUT(savedCheck: makeCheck(checkDate: .distantPast, lastNoticeDate: lastNoticeDate))

        await setup.sut.startCheckIfNeeded()?.value

        let saved = try #require(setup.storage.savedCheck)
        #expect(try #require(saved.lastNoticeDate) == lastNoticeDate)
    }

    @Test
    func `Notice is withheld when its date cannot be saved`() {
        let sut = makeSUT(savedCheck: makeCheck(), savingFails: true).sut

        #expect(sut.claimUpdateNotice() == nil)
    }
}

// MARK: - Helpers
private extension BackgroundVersionCheckerTests {
    static let interval: TimeInterval = 86_400
    static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    enum TestError: Error {
        case lookup, save
    }

    func makeCheck(latestVersion: String = "2.0.0", checkDate: Date = now, lastNoticeDate: Date? = nil) -> SavedVersionCheck {
        return .init(latestVersion: latestVersion, checkDate: checkDate, lastNoticeDate: lastNoticeDate)
    }

    final class MockVersionLoader: VersionLoader {
        private let version: VersionNumber
        private let throwError: Bool
        private let gate = AsyncStream<Void>.makeStream()

        init(version: VersionNumber, throwError: Bool, isSuspended: Bool) {
            self.version = version
            self.throwError = throwError

            if !isSuspended { resume() }
        }

        func resume() {
            gate.continuation.finish()
        }

        func loadVersionNumber() async throws -> VersionNumber {
            for await _ in gate.stream { }

            if throwError { throw TestError.lookup }

            return version
        }
    }

    final class MockStorage: VersionCheckStorage, @unchecked Sendable {
        private let throwError: Bool
        private(set) var savedCheck: SavedVersionCheck?

        init(savedCheck: SavedVersionCheck?, throwError: Bool) {
            self.savedCheck = savedCheck
            self.throwError = throwError
        }

        func load() -> SavedVersionCheck? {
            return savedCheck
        }

        func save(_ check: SavedVersionCheck) throws {
            if throwError { throw TestError.save }

            savedCheck = check
        }
    }
}

// MARK: - SUT
private extension BackgroundVersionCheckerTests {
    func makeSUT(
        installedVersion: String = "1.0.0",
        onlineVersion: VersionNumber = .init(majorNum: 2, minorNum: 0, patchNum: 0),
        lookupFails: Bool = false,
        isSuspended: Bool = false,
        savedCheck: SavedVersionCheck? = nil,
        savingFails: Bool = false
    ) -> (sut: BackgroundVersionChecker, loader: MockVersionLoader, storage: MockStorage) {
        let loader = MockVersionLoader(version: onlineVersion, throwError: lookupFails, isSuspended: isSuspended)
        let storage = MockStorage(savedCheck: savedCheck, throwError: savingFails)
        let sut = BackgroundVersionChecker(
            installedVersion: installedVersion,
            online: loader,
            interval: Self.interval,
            debugEnabled: false,
            storage: storage,
            currentDate: { Self.now }
        )

        return (sut, loader, storage)
    }
}
