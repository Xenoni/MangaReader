import XCTest
import Foundation

/// La app se compila de dos formas: con xtool (xtool.yml + MangaReader-Info.plist) y en el CI con
/// XcodeGen (project.yml). Si se separan, el IPA publicado no sería el que se prueba en el iPhone.
final class BuildConfigTests: XCTestCase {
    private func file(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
    }

    private func value(of key: String, in yaml: String) -> String? {
        yaml.split(separator: "\n")
            .first { $0.trimmingCharacters(in: .whitespaces).hasPrefix("\(key):") }
            .map { String($0.split(separator: ":", maxSplits: 1)[1]).trimmingCharacters(in: .whitespaces) }
    }

    func testBothBuildsUseTheSameBundleIDAndBackgroundTask() throws {
        let xtool = try file("xtool.yml")
        let project = try file("project.yml")
        let plist = try file("MangaReader-Info.plist")

        let bundleID = try XCTUnwrap(value(of: "bundleID", in: xtool))
        XCTAssertEqual(value(of: "PRODUCT_BUNDLE_IDENTIFIER", in: project), bundleID)
        XCTAssertTrue(plist.contains("<string>\(bundleID).download</string>"))
        XCTAssertTrue(project.contains("- \(bundleID).download"))
    }

    func testBothBuildsUseTheSameIcon() throws {
        let xtool = try file("xtool.yml")
        let project = try file("project.yml")
        let icon = try XCTUnwrap(value(of: "iconPath", in: xtool))
        XCTAssertTrue(project.contains("- path: \(icon)"))
        XCTAssertEqual(value(of: "CFBundleIconFile", in: project), "AppIcon")
    }
}
