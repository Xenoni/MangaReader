import XCTest
import Foundation
@testable import MangaCore

/// The app's license notice must not drift from the repository's files.
final class LicensesTests: XCTestCase {
    private func file(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
    }

    func testTheAppLicenseMatchesLICENSE() throws {
        XCTAssertEqual(Licenses.app, try file("LICENSE").trimmingCharacters(in: .newlines))
    }

    func testEveryThirdPartyNoticeIsInTheNoticesFile() throws {
        let notices = try file("THIRD_PARTY_NOTICES.md")
        XCTAssertTrue(notices.contains(Licenses.swiftSoup))
        XCTAssertEqual(Licenses.all.map(\.name), ["MangaReader", "SwiftSoup 2.14.3"])
    }
}
