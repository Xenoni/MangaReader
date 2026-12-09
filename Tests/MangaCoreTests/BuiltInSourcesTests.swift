import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

final class BuiltInSourcesTests: XCTestCase {
    private func example(_ name: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard let data = try? Data(contentsOf: root.appendingPathComponent("docs/\(name)")) else {
            throw XCTSkip("docs/\(name) wasn't found")
        }
        return data
    }

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("builtin-\(UUID().uuidString)", isDirectory: true)
    }

    /// Test built-in sources: the public app ships none, but the mechanism stays.
    private func included() throws -> [SourceDefinition] {
        [
            try SourceDefinition.decode(try example("example-html.json")),
            try SourceDefinition.decode(try example("example-html-headers.json")),
        ]
    }

    func testThePublicAppOnlyIncludesMangaDex() {
        XCTAssertEqual(BuiltInSources.definitions, [])
        XCTAssertEqual(BuiltInSources.ids, ["mangadex"])
        XCTAssertEqual(SourceRegistry.make(settings: AppSettings()).sources.map { $0.id }, ["mangadex"])
    }

    func testEveryExampleFileIsAValidSource() throws {
        let names = try FileManager.default.contentsOfDirectory(
            atPath: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("docs").path
        ).filter { $0.hasPrefix("example-") && $0.hasSuffix(".json") }
        XCTAssertEqual(names.count, 5)
        for name in names {
            let definition = try SourceDefinition.decode(try example(name))
            // Third-party examples don't go in the repository: only MangaDex and example domains.
            let host = URL(string: definition.baseURL)?.host ?? ""
            XCTAssertTrue(host.hasSuffix("example.org") || host == "api.mangadex.org", "\(name): \(host)")
        }
    }

    func testRegistryHasMangaDexThenTheIncludedThenTheImported() throws {
        var custom = try included()[0]
        custom.id = "otra"
        custom.name = "Otra"

        let registry = SourceRegistry.make(settings: AppSettings(), custom: [custom], builtIn: try included())

        XCTAssertEqual(registry.sources.map { $0.id }, ["mangadex", "example-html", "example-headers", "otra"])
        XCTAssertTrue(registry.source(id: "example-headers") is HTMLSource)
    }

    func testAnImportedSourceCannotReplaceAnIncludedOne() throws {
        var impostor = try included()[1]
        impostor.name = "Something else"

        let registry = SourceRegistry.make(settings: AppSettings(), custom: [impostor], builtIn: try included())

        XCTAssertEqual(registry.source(id: "example-headers")?.name, "Headers example")
        XCTAssertEqual(registry.sources.count, 3)
    }

    func testDisabledSourcesAreHiddenFromBrowsingButStillResolvable() throws {
        let registry = SourceRegistry.make(settings: AppSettings(), builtIn: try included())

        let enabled = registry.enabledSources(disabled: ["example-headers", "does-not-exist"])

        XCTAssertEqual(enabled.map { $0.id }, ["mangadex", "example-html"])
        XCTAssertNotNil(registry.source(id: "example-headers"))   // to open what you had already saved
        XCTAssertTrue(registry.enabledSources(disabled: ["mangadex", "example-html", "example-headers"]).isEmpty)
    }

    func testImportingMangaDexIsRejected() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)
        var object = try JSONSerialization.jsonObject(with: try example("example-html.json")) as? [String: Any] ?? [:]
        object["id"] = "mangadex"

        XCTAssertThrowsError(try store.add(try JSONSerialization.data(withJSONObject: object))) { error in
            XCTAssertEqual(error as? SourceDefinitionError, .reservedID("mangadex"))
        }
        XCTAssertTrue(store.list().isEmpty)
    }

    /// Sources that are no longer built in can be imported with the same id, so what you
    /// saved from them (library, downloads) opens again.
    func testFormerlyIncludedSourcesCanBeImportedAgain() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)

        let definition = try store.add(try example("example-html-headers.json"))
        store.purgeBuiltIns()

        XCTAssertEqual(store.list().map(\.id), [definition.id])
    }
}
