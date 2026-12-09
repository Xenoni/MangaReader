import XCTest
import Foundation

/// The app is built two ways: with xtool (xtool.yml + MangaReader-Info.plist) and in CI with
/// XcodeGen (project.yml). If they drift apart, the published IPA wouldn't be the one tested on the iPhone.
final class BuildConfigTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func file(_ name: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(name), encoding: .utf8)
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

    /// Without `CFBundleLocalizations`, iOS treats the app as English-only and never picks the Spanish strings.
    func testBothBuildsDeclareTheSameLanguages() throws {
        let project = try file("project.yml")
        let plist = try file("MangaReader-Info.plist")
        let resources = Self.root.appendingPathComponent("Sources/MangaCore/Resources")
        let languages = try FileManager.default.contentsOfDirectory(atPath: resources.path)
            .filter { $0.hasSuffix(".lproj") }
            .map { String($0.dropLast(".lproj".count)) }
            .sorted()
        XCTAssertEqual(languages, ["en", "es"])

        XCTAssertTrue(project.contains("CFBundleLocalizations:\n" + languages.map { "          - \($0)\n" }.joined()))
        XCTAssertTrue(plist.contains("<key>CFBundleLocalizations</key>\n\t<array>\n"
            + languages.map { "\t\t<string>\($0)</string>\n" }.joined() + "\t</array>"))
        XCTAssertEqual(value(of: "CFBundleDevelopmentRegion", in: project), "en")
        XCTAssertTrue(plist.contains("<key>CFBundleDevelopmentRegion</key>\n\t<string>en</string>"))
    }
}
