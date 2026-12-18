import Testing
@testable import NnVersionKit

struct VersionCheckerTests {
    @Test
    func `Reports up to date when the installed version matches the latest`() async throws {
        let version = VersionNumber(majorNum: 1, minorNum: 2, patchNum: 3)
        let (sut, device, online) = makeSUT(deviceResult: .success(version), onlineResult: .success(version))

        let result = try await sut.check(device: device, online: online)

        #expect(result.status == .upToDate)
    }

    @Test
    func `Reports an available update when behind within the policy`() async throws {
        let (sut, device, online) = makeSUT(onlineResult: .success(.init(majorNum: 1, minorNum: 5, patchNum: 0)))

        let result = try await sut.check(device: device, online: online, policy: .minor(allowedPreviousVersions: 5))

        #expect(result.status == .updateAvailable)
    }

    @Test
    func `Reports a required update when behind beyond the policy`() async throws {
        let (sut, device, online) = makeSUT(onlineResult: .success(.init(majorNum: 1, minorNum: 5, patchNum: 0)))

        let result = try await sut.check(device: device, online: online, policy: .minor(allowedPreviousVersions: 4))

        #expect(result.status == .updateRequired)
    }

    @Test
    func `Only a new major version requires an update when no policy is given`() async throws {
        let (sut, device, online) = makeSUT(onlineResult: .success(.init(majorNum: 1, minorNum: 9, patchNum: 9)))

        let result = try await sut.check(device: device, online: online)

        #expect(result.status == .updateAvailable)
    }

    @Test
    func `Result includes the installed and latest versions`() async throws {
        let deviceVersion = VersionNumber(majorNum: 1, minorNum: 2, patchNum: 3)
        let onlineVersion = VersionNumber(majorNum: 2, minorNum: 3, patchNum: 4)
        let (sut, device, online) = makeSUT(deviceResult: .success(deviceVersion), onlineResult: .success(onlineVersion))

        let result = try await sut.check(device: device, online: online)

        #expect(result.deviceVersion == deviceVersion)
        #expect(result.onlineVersion == onlineVersion)
    }
}


// MARK: - Errors
extension VersionCheckerTests {
    @Test
    func `Surfaces the original error when the installed version fails to load`() async {
        let (sut, device, online) = makeSUT(deviceResult: .failure(TestError.device))

        await #expect(throws: TestError.device) {
            try await sut.check(device: device, online: online)
        }
    }

    @Test
    func `Surfaces the original error when the latest version fails to load`() async {
        let (sut, device, online) = makeSUT(onlineResult: .failure(TestError.online))

        await #expect(throws: TestError.online) {
            try await sut.check(device: device, online: online)
        }
    }

    @Test
    func `Surfaces the installed version error first when both versions fail to load`() async {
        let (sut, device, online) = makeSUT(deviceResult: .failure(TestError.device), onlineResult: .failure(TestError.online))

        await #expect(throws: TestError.device) {
            try await sut.check(device: device, online: online)
        }
    }
}


// MARK: - Helpers
private extension VersionCheckerTests {
    typealias LoaderResult = Result<VersionNumber, Error>

    enum TestError: Error, Equatable {
        case device, online
    }

    final class MockVersionLoader: VersionLoader {
        private let result: LoaderResult

        init(result: LoaderResult) {
            self.result = result
        }

        func loadVersionNumber() async throws -> VersionNumber {
            return try result.get()
        }
    }
}


// MARK: - SUT
private extension VersionCheckerTests {
    func makeSUT(
        deviceResult: LoaderResult = .success(.init(majorNum: 1, minorNum: 0, patchNum: 0)),
        onlineResult: LoaderResult = .success(.init(majorNum: 1, minorNum: 0, patchNum: 0))
    ) -> (sut: VersionChecker.Type, device: MockVersionLoader, online: MockVersionLoader) {
        return (VersionChecker.self, .init(result: deviceResult), .init(result: onlineResult))
    }
}
