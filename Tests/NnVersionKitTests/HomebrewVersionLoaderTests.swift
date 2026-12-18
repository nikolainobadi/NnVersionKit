import Testing
import Foundation
@testable import NnVersionKit

struct HomebrewVersionLoaderTests {
    @Test
    func `Cask is read from the Casks folder of the tap repository`() async throws {
        let (sut, service) = makeSUT(tap: "nikolainobadi/nn", package: .cask("shellboss"))

        _ = try await sut.loadVersionNumber()

        let url = try #require(service.requestedURL)
        #expect(url.absoluteString == "https://raw.githubusercontent.com/nikolainobadi/homebrew-nn/HEAD/Casks/shellboss.rb")
    }

    @Test
    func `Formula is read from the Formula folder of the tap repository`() async throws {
        let (sut, service) = makeSUT(tap: "nikolainobadi/nn", package: .formula("nnapp"))

        _ = try await sut.loadVersionNumber()

        let url = try #require(service.requestedURL)
        #expect(url.absoluteString == "https://raw.githubusercontent.com/nikolainobadi/homebrew-nn/HEAD/Formula/nnapp.rb")
    }
}


// MARK: - Version Parsing
extension HomebrewVersionLoaderTests {
    @Test(arguments: ["", "  ", "    ", "\t"])
    func `Reads the version regardless of line indentation`(indentation: String) async throws {
        let sut = makeSUT(contents: makePackageFile(versionLine: "\(indentation)version \"2.3.4\"")).sut

        let version = try await sut.loadVersionNumber()

        #expect(version == VersionNumber(majorNum: 2, minorNum: 3, patchNum: 4))
    }

    @Test
    func `Uses the first version when several are declared`() async throws {
        let sut = makeSUT(contents: makePackageFile(versionLine: "  version \"2.3.4\"\n  version \"9.9.9\"")).sut

        let version = try await sut.loadVersionNumber()

        #expect(version == VersionNumber(majorNum: 2, minorNum: 3, patchNum: 4))
    }

    @Test
    func `Ignores a commented out version`() async throws {
        let sut = makeSUT(contents: makePackageFile(versionLine: "  # version \"9.9.9\"\n  version \"2.3.4\"")).sut

        let version = try await sut.loadVersionNumber()

        #expect(version == VersionNumber(majorNum: 2, minorNum: 3, patchNum: 4))
    }
}


// MARK: - Errors
extension HomebrewVersionLoaderTests {
    @Test(arguments: ["", "nn", "nikolainobadi/", "/nn", "nikolainobadi/nn/extra", "nikolai nobadi/nn"])
    func `Rejects a tap that is not an owner and name`(tap: String) async {
        let sut = makeSUT(tap: tap).sut

        await #expect(throws: HomebrewVersionError.invalidTap) {
            try await sut.loadVersionNumber()
        }
    }

    @Test(arguments: ["404: Not Found", "", "cask \"shellboss\" do\n  version :latest\nend"])
    func `Reports a missing version when the response does not declare one`(contents: String) async {
        let sut = makeSUT(contents: contents).sut

        await #expect(throws: HomebrewVersionError.versionNotFound) {
            try await sut.loadVersionNumber()
        }
    }

    @Test
    func `Rejects a version with non-numeric segments`() async {
        let sut = makeSUT(contents: makePackageFile(versionLine: "  version \"2.3.beta\"")).sut

        await #expect(throws: VersionKitError.missingNumber) {
            try await sut.loadVersionNumber()
        }
    }

    @Test
    func `Surfaces the original error when the network fails`() async {
        let sut = makeSUT(throwError: true).sut

        await #expect(throws: TestError.network) {
            try await sut.loadVersionNumber()
        }
    }
}


// MARK: - Helpers
private extension HomebrewVersionLoaderTests {
    enum TestError: Error {
        case network
    }

    func makePackageFile(versionLine: String) -> String {
        return """
        cask "shellboss" do
        \(versionLine)
          sha256 "abc123"

          url "https://example.com/releases/#{version}/ShellBoss.zip"
        end
        """
    }

    final class MockNetworkService: NetworkService, @unchecked Sendable {
        private let contents: String
        private let throwError: Bool
        private(set) var requestedURL: URL?

        init(contents: String, throwError: Bool) {
            self.contents = contents
            self.throwError = throwError
        }

        func fetchData(from url: URL) async throws -> Data {
            if throwError { throw TestError.network }

            requestedURL = url

            return Data(contents.utf8)
        }
    }
}


// MARK: - SUT
private extension HomebrewVersionLoaderTests {
    func makeSUT(
        tap: String = "nikolainobadi/nn",
        package: HomebrewPackage = .cask("shellboss"),
        contents: String? = nil,
        throwError: Bool = false
    ) -> (sut: HomebrewVersionLoader, service: MockNetworkService) {
        let service = MockNetworkService(contents: contents ?? makePackageFile(versionLine: "  version \"1.0.0\""), throwError: throwError)

        return (.init(tap: tap, package: package, service: service), service)
    }
}
