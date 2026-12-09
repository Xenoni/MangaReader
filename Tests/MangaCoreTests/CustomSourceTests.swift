import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

// MARK: - Ayudas

private func json(_ object: Any) -> Data {
    (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

private func parse(_ text: String) -> Any {
    (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])) ?? NSNull()
}

/// Minimal valid definition; the tests modify it.
private func minimal() -> [String: Any] {
    [
        "id": "demo",
        "name": "Demo",
        "baseURL": "https://api.demo.org",
        "popular": ["url": "/popular?page={page}", "list": "items", "id": "id", "title": "name", "cover": "cover"],
        "search": ["url": "/search?q={query}&page={page}", "list": "items", "id": "id", "title": "name"],
        "chapters": ["url": "/manga/{id}/chapters", "list": "chapters", "id": "id", "number": "num",
                     "title": "title", "date": "date"],
        "pages": ["url": "/chapters/{id}/pages", "list": "images"],
    ]
}

private func definition(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> SourceDefinition {
    var object = minimal()
    change(&object)
    return try SourceDefinition.decode(json(object))
}

/// Fake client that answers based on the request's path.
private func router(
    _ routes: [String: String],
    status: Int = 200,
    onRequest: (@Sendable (URLRequest) -> Void)? = nil
) -> MockClient {
    MockClient { request in
        onRequest?(request)
        let path = request.url?.path ?? ""
        return (Data((routes[path] ?? "{}").utf8), status)
    }
}

// MARK: - Rutas JSON

final class JSONPathTests: XCTestCase {
    private let doc = parse(#"""
    { "a": { "b": [10, { "c": "x" }], "n": 12, "f": 12.5, "z": null, "blank": "  " },
      "rel": [ { "type": "author", "v": "A" }, { "type": "cover", "v": "C" } ],
      "base": "https://h" }
    """#)

    private func text(_ path: String, item: Any? = nil) -> String? {
        JSONPath.string(from: JSONPath.resolve(path, item: item ?? doc, root: doc))
    }

    func testNestedKeysAndArrayIndex() {
        XCTAssertEqual(text("a.b.1.c"), "x")
        XCTAssertEqual(text("a.b.0"), "10")
    }

    func testNumbersBecomeText() {
        XCTAssertEqual(text("a.n"), "12")
        XCTAssertEqual(text("a.f"), "12.5")
    }

    func testMissingNullAndBlankAreNil() {
        XCTAssertNil(text("a.nope"))
        XCTAssertNil(text("a.z"))
        XCTAssertNil(text("a.blank"))
        XCTAssertNil(text("a.b.9"))
        XCTAssertNil(text("a.n.deeper"))
    }

    func testFilterPicksTheFirstMatchingElement() {
        XCTAssertEqual(text("rel[type=cover].v"), "C")
        XCTAssertEqual(text("rel[type=author].v"), "A")
        XCTAssertNil(text("rel[type=other].v"))
    }

    func testDotIsTheItemAndDollarIsTheRoot() {
        let item = JSONPath.resolve("a", item: doc, root: doc)
        XCTAssertEqual(text("$.base", item: item), "https://h")
        XCTAssertEqual(JSONPath.string(from: JSONPath.resolve(".", item: "texto", root: doc)), "texto")
        XCTAssertEqual(text("n", item: item), "12")
    }

    func testTemplates() {
        XCTAssertEqual(JSONPath.text("{$.base}/x/{a.n}.jpg", item: doc, root: doc), "https://h/x/12.jpg")
        // If a part is missing, the whole template fails.
        XCTAssertNil(JSONPath.text("{$.base}/{a.nope}", item: doc, root: doc))
        // Without braces it's a path, not a template.
        XCTAssertEqual(JSONPath.text("a.b.1.c", item: doc, root: doc), "x")
    }

    func testFirstOptionThatExistsWins() {
        let spec = FieldSpec(["a.nope", "a.z", "a.b.1.c", "a.n"])
        XCTAssertEqual(JSONPath.first(spec, item: doc, root: doc), "x")
        XCTAssertNil(JSONPath.first(FieldSpec(["a.nope"]), item: doc, root: doc))
    }

    func testFieldSpecDecodesStringOrArray() throws {
        struct Holder: Codable { var f: FieldSpec }
        let one = try JSONDecoder().decode(Holder.self, from: Data(#"{"f":"a.b"}"#.utf8))
        let many = try JSONDecoder().decode(Holder.self, from: Data(#"{"f":["a","b"]}"#.utf8))
        XCTAssertEqual(one.f.options, ["a.b"])
        XCTAssertEqual(many.f.options, ["a", "b"])
        let back = try JSONDecoder().decode(Holder.self, from: JSONEncoder().encode(many))
        XCTAssertEqual(back.f, many.f)
    }
}

// MARK: - Validation

final class SourceDefinitionTests: XCTestCase {
    func testMinimalDefinitionIsValid() throws {
        let value = try definition()
        XCTAssertEqual(value.id, "demo")
        XCTAssertNil(value.search?.cover)
    }

    func testInvalidIDs() {
        for bad in ["Demo", "a", "with space", "../../x", "x_y", String(repeating: "a", count: 41)] {
            XCTAssertThrowsError(try definition { $0["id"] = bad }, bad) { error in
                XCTAssertEqual(error as? SourceDefinitionError, .invalidID(bad))
            }
        }
    }

    func testReservedID() {
        XCTAssertThrowsError(try definition { $0["id"] = "mangadex" }) { error in
            XCTAssertEqual(error as? SourceDefinitionError, .reservedID("mangadex"))
        }
    }

    func testEmptyNameAndUnsupportedType() {
        XCTAssertThrowsError(try definition { $0["name"] = "  " }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .emptyName)
        }
        XCTAssertThrowsError(try definition { $0["type"] = "xml" }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .unsupportedType("xml"))
        }
    }

    func testOnlyHTTPSIsAccepted() {
        XCTAssertThrowsError(try definition { $0["baseURL"] = "http://api.demo.org" }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .insecureURL("baseURL"))
        }
        XCTAssertThrowsError(try definition {
            var chapters = $0["chapters"] as? [String: Any] ?? [:]
            chapters["url"] = "http://otro.org/{id}"
            $0["chapters"] = chapters
        }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .insecureURL("chapters.url"))
        }
    }

    func testMissingSectionNamesTheField() {
        XCTAssertThrowsError(try definition { $0["chapters"] = nil }) { error in
            guard case .invalidJSON(let detail)? = error as? SourceDefinitionError else {
                return XCTFail("Should have been invalidJSON")
            }
            XCTAssertTrue(detail.contains("chapters"), detail)
        }
    }

    func testEmptyRequiredFieldIsRejected() {
        XCTAssertThrowsError(try definition {
            var popular = $0["popular"] as? [String: Any] ?? [:]
            popular["title"] = ""
            $0["popular"] = popular
        }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .missing("popular.title"))
        }
    }

    func testInvalidOrderAndDateFormat() {
        XCTAssertThrowsError(try definition {
            var chapters = $0["chapters"] as? [String: Any] ?? [:]
            chapters["order"] = "random"
            $0["chapters"] = chapters
        }) {
            guard case .invalidValue("chapters.order", _)? = $0 as? SourceDefinitionError else {
                return XCTFail("Should have been invalidValue")
            }
        }
        XCTAssertThrowsError(try definition {
            var chapters = $0["chapters"] as? [String: Any] ?? [:]
            chapters["dateFormat"] = "dd/mm"
            $0["chapters"] = chapters
        })
    }

    func testGarbageAndOversizedFiles() {
        XCTAssertThrowsError(try SourceDefinition.decode(Data("this is not json".utf8)))
        XCTAssertThrowsError(try SourceDefinition.decode(Data(repeating: 32, count: SourceDefinition.maxFileSize + 1))) {
            XCTAssertEqual($0 as? SourceDefinitionError, .tooLarge)
        }
    }

    func testErrorsHaveReadableMessages() {
        XCTAssertTrue(SourceDefinitionError.reservedID("mangadex").localizedDescription.contains("reserved"))
        XCTAssertTrue(SourceDefinitionError.insecureURL("baseURL").localizedDescription.contains("https"))
    }
}

// MARK: - JSON source

final class JSONSourceTests: XCTestCase {
    private let manga = Manga(id: "m 1", sourceID: "demo", title: "T")

    func testPopularReadsTheListAndBuildsTheURL() async throws {
        let seen = CallLog()
        let source = JSONSource(
            definition: try definition(),
            client: router(
                ["/popular": #"""
                { "items": [ { "id": 7, "name": "Uno", "cover": "https://img.demo.org/1.jpg" },
                             { "id": "b", "name": "Dos" },
                             { "name": "Sin id" } ] }
                """#],
                onRequest: { request in
                    if request.url?.absoluteString == "https://api.demo.org/popular?page=2" { seen.add(1) }
                }
            )
        )

        let result = try await source.popular(page: 2)

        XCTAssertEqual(seen.values, [1])
        XCTAssertEqual(result.map(\.id), ["7", "b"])        // the one without an id is dropped; numbers are accepted
        XCTAssertEqual(result[0].sourceID, "demo")
        XCTAssertEqual(result[0].coverURL?.absoluteString, "https://img.demo.org/1.jpg")
        XCTAssertNil(result[1].coverURL)
    }

    func testSearchEncodesTheQuery() async throws {
        let seen = CallLog()
        let source = JSONSource(
            definition: try definition(),
            client: router(["/search": #"{ "items": [] }"#], onRequest: { request in
                if request.url?.absoluteString == "https://api.demo.org/search?q=a%20b%26c%3Dd&page=1" { seen.add(1) }
            })
        )

        _ = try await source.search(query: "a b&c=d", page: 1)

        XCTAssertEqual(seen.values, [1])
    }

    func testSourceWithoutSearchReturnsNothing() async throws {
        let source = JSONSource(definition: try definition { $0["search"] = nil }, client: router([:]))
        let result = try await source.search(query: "x", page: 1)
        XCTAssertTrue(result.isEmpty)
    }

    func testOffsetAndPageStart() async throws {
        let seen = CallLog()
        let source = JSONSource(
            definition: try definition {
                $0["pageSize"] = 10
                $0["pageStart"] = 0
                var popular = $0["popular"] as? [String: Any] ?? [:]
                popular["url"] = "/popular?p={page}&o={offset}"
                $0["popular"] = popular
            },
            client: router(["/popular": #"{ "items": [] }"#], onRequest: { request in
                if request.url?.query == "p=2&o=20" { seen.add(1) }
            })
        )

        _ = try await source.popular(page: 3)

        XCTAssertEqual(seen.values, [1])
    }

    func testRelativeCoverIsJoinedWithBaseURLAndInsecureOnesAreDropped() async throws {
        let source = JSONSource(
            definition: try definition(),
            client: router(["/popular": #"""
            { "items": [ { "id": "a", "name": "A", "cover": "/img/a.jpg" },
                         { "id": "b", "name": "B", "cover": "http://inseguro.org/b.jpg" } ] }
            """#])
        )

        let result = try await source.popular(page: 1)

        XCTAssertEqual(result[0].coverURL?.absoluteString, "https://api.demo.org/img/a.jpg")
        XCTAssertNil(result[1].coverURL)
    }

    func testChaptersParseNumbersAndDatesAndUseTheMangaID() async throws {
        let seen = CallLog()
        let source = JSONSource(
            definition: try definition(),
            client: router(
                ["/manga/m 1/chapters": #"""
                { "chapters": [ { "id": "c1", "num": "1", "title": "Inicio", "date": "2022-01-01T00:00:00+00:00" },
                                { "id": "c2", "num": 1.5, "date": "not a date" },
                                { "num": "3" } ] }
                """#],
                onRequest: { request in
                    if request.url?.absoluteString == "https://api.demo.org/manga/m%201/chapters" { seen.add(1) }
                }
            )
        )

        let chapters = try await source.chapters(for: manga)

        XCTAssertEqual(seen.values, [1])
        XCTAssertEqual(chapters.map(\.id), ["m 1::c1", "m 1::c2"])
        XCTAssertEqual(chapters[0].number, 1)
        XCTAssertEqual(chapters[0].title, "Inicio")
        XCTAssertEqual(chapters[0].mangaID, "m 1")
        XCTAssertEqual(chapters[0].publishedAt, ISO8601DateFormatter().date(from: "2022-01-01T00:00:00+00:00"))
        XCTAssertEqual(chapters[1].number, 1.5)
        XCTAssertNil(chapters[1].publishedAt)
    }

    func testDescendingChaptersAreReversedToReadingOrder() async throws {
        let source = JSONSource(
            definition: try definition {
                var chapters = $0["chapters"] as? [String: Any] ?? [:]
                chapters["order"] = "desc"
                $0["chapters"] = chapters
            },
            client: router(["/manga/m 1/chapters": #"{ "chapters": [ { "id": "c3" }, { "id": "c2" }, { "id": "c1" } ] }"#])
        )

        let chapters = try await source.chapters(for: manga)

        XCTAssertEqual(chapters.map(\.id), ["m 1::c1", "m 1::c2", "m 1::c3"])
    }

    func testUnixDates() {
        XCTAssertEqual(JSONSource.parseDate("1700000000", format: "unix"), Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(JSONSource.parseDate("1700000000000", format: "unixMillis"), Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertNotNil(JSONSource.parseDate("2022-01-01T00:00:00.123Z", format: nil))
        XCTAssertNil(JSONSource.parseDate("ayer", format: nil))
    }

    func testPagesKeepOnlyHTTPSImagesInOrder() async throws {
        let source = JSONSource(
            definition: try definition(),
            client: router(["/chapters/c1/pages": #"""
            { "images": [ "https://cdn.demo.org/1.jpg", "http://inseguro.org/x.jpg", "/rel/3.jpg" ] }
            """#])
        )

        let pages = try await source.pages(for: Chapter(id: "c1", mangaID: "m1"))

        XCTAssertEqual(pages.map(\.index), [0, 1])
        XCTAssertEqual(pages.map(\.url.absoluteString), ["https://cdn.demo.org/1.jpg", "https://api.demo.org/rel/3.jpg"])
    }

    func testMissingListThrowsAReadableError() async throws {
        let source = JSONSource(definition: try definition(), client: router(["/popular": #"{ "other": [] }"#]))
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Should have failed")
        } catch let SourceError.decoding(message) {
            XCTAssertTrue(message.contains("items"), message)
        }
    }

    func testRootArrayWorksWithoutListPath() async throws {
        let source = JSONSource(
            definition: try definition {
                var popular = $0["popular"] as? [String: Any] ?? [:]
                popular["list"] = nil
                $0["popular"] = popular
            },
            client: router(["/popular": #"[ { "id": "a", "name": "A" } ]"#])
        )
        let result = try await source.popular(page: 1)
        XCTAssertEqual(result.map(\.id), ["a"])
    }

    func testBadStatusAndInvalidJSON() async throws {
        let failing = JSONSource(definition: try definition(), client: router([:], status: 503))
        do {
            _ = try await failing.popular(page: 1)
            XCTFail("Should have failed")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(503))
        }

        let broken = JSONSource(definition: try definition(), client: router(["/popular": "<html>"]))
        do {
            _ = try await broken.popular(page: 1)
            XCTFail("Should have failed")
        } catch let SourceError.decoding(message) {
            XCTAssertTrue(message.contains("JSON"), message)
        }
    }

    func testSlowSourceFailsWithTimeoutInsteadOfHanging() async throws {
        struct HangingClient: HTTPClient {
            func data(for request: URLRequest) async throws -> (Data, URLResponse) {
                try await Task.sleep(nanoseconds: 30_000_000_000)
                throw SourceError.notFound
            }
        }
        let source = JSONSource(definition: try definition(), client: HangingClient(), timeout: 0.2)
        let started = Date()
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Should have failed")
        } catch {
            XCTAssertEqual(error as? SourceError, .timeout)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testSourceErrorsHaveReadableMessages() {
        XCTAssertTrue(SourceError.timeout.localizedDescription.contains("didn't answer"))
        XCTAssertTrue(SourceError.badStatus(503).localizedDescription.contains("503"))
    }

    func testUnknownURLVariableIsAnError() async throws {
        let source = JSONSource(
            definition: try definition {
                var popular = $0["popular"] as? [String: Any] ?? [:]
                popular["url"] = "/popular?x={desconocida}"
                $0["popular"] = popular
            },
            client: router([:])
        )
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Should have failed")
        } catch {
            XCTAssertEqual(error as? SourceError, .invalidURL)
        }
    }

    func testCustomHeadersAreSent() async throws {
        let seen = CallLog()
        let source = JSONSource(
            definition: try definition { $0["headers"] = ["X-Token": "abc"] },
            client: router(["/popular": #"{ "items": [] }"#], onRequest: { request in
                if request.value(forHTTPHeaderField: "X-Token") == "abc" { seen.add(1) }
            })
        )
        _ = try await source.popular(page: 1)
        XCTAssertEqual(seen.values, [1])
    }

    // MARK: - The documentation's example (MangaDex) against the test responses

    private func example() throws -> SourceDefinition {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appendingPathComponent("docs/example-mangadex.json")
        guard let data = try? Data(contentsOf: file) else {
            throw XCTSkip("docs/example-mangadex.json wasn't found")
        }
        return try SourceDefinition.decode(data)
    }

    func testDocumentationExampleParsesMangaDexResponses() async throws {
        let seen = CallLog()
        let client = MockClient { request in
            let url = request.url!
            switch url.path {
            case "/manga" where url.query?.contains("offset=24") == true:
                seen.add(24)
                return (Data(Fixtures.mangaList.utf8), 200)
            case "/manga":
                return (Data(Fixtures.mangaList.utf8), 200)
            case "/manga/m1/feed":
                return (Data(Fixtures.chapterFeed.utf8), 200)
            case "/at-home/server/ch1":
                return (Data(Fixtures.atHome.utf8), 200)
            default:
                return (Data("{}".utf8), 404)
            }
        }
        let source = JSONSource(definition: try example(), client: client)

        let list = try await source.popular(page: 1)
        XCTAssertEqual(list.map(\.title), ["Hoshi no Ko", "Second"])
        XCTAssertEqual(list[0].coverURL?.absoluteString, "https://uploads.mangadex.org/covers/m1/cover1.jpg.256.jpg")
        XCTAssertEqual(list[0].summary, "A story.")
        XCTAssertNil(list[1].coverURL)

        _ = try await source.search(query: "hoshi", page: 2)
        XCTAssertEqual(seen.values, [24])

        let chapters = try await source.chapters(for: list[0])
        XCTAssertEqual(chapters.map(\.id), ["m1::ch1", "m1::ch2", "m1::ch3"])
        XCTAssertEqual(chapters[1].number, 1.5)
        XCTAssertEqual(chapters[0].language, "es-la")

        let pages = try await source.pages(for: chapters[0])
        XCTAssertEqual(pages.map(\.url.absoluteString), [
            "https://cdn.example.org/data/abc/1.png",
            "https://cdn.example.org/data/abc/2.png",
        ])
    }
}

// MARK: - Store and registry

final class SourceStoreTests: XCTestCase {
    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("sources-\(UUID().uuidString)", isDirectory: true)
    }

    private func file(id: String, name: String) -> Data {
        var object = minimal()
        object["id"] = id
        object["name"] = name
        return json(object)
    }

    func testAddListAndRemove() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)
        XCTAssertTrue(store.list().isEmpty)

        let added = try store.add(file(id: "zeta", name: "Zeta"))
        try store.add(file(id: "alfa", name: "Alfa"))

        XCTAssertEqual(added.id, "zeta")
        XCTAssertEqual(store.list().map(\.name), ["Alfa", "Zeta"])   // sorted by name

        store.remove(id: "zeta")
        XCTAssertEqual(store.list().map(\.id), ["alfa"])
    }

    func testImportingTheSameIDUpdatesIt() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)

        try store.add(file(id: "demo", name: "Viejo"))
        try store.add(file(id: "demo", name: "Nuevo"))

        XCTAssertEqual(store.list().map(\.name), ["Nuevo"])
    }

    func testInvalidFileIsRejectedAndNothingIsWritten() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)

        XCTAssertThrowsError(try store.add(Data("{}".utf8)))
        XCTAssertThrowsError(try store.add(file(id: "mangadex", name: "Falsa")))

        XCTAssertTrue(store.list().isEmpty)
    }

    func testBrokenOrMisnamedFilesAreIgnored() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)
        try store.add(file(id: "bueno", name: "Bueno"))
        try Data("basura".utf8).write(to: directory.appendingPathComponent("roto.json"))
        // Valid file but with a name that doesn't match its id.
        try file(id: "otro", name: "Otro").write(to: directory.appendingPathComponent("distinto.json"))

        XCTAssertEqual(store.list().map(\.id), ["bueno"])
    }

    func testRemoveIgnoresPathTraversal() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let outside = directory.deletingLastPathComponent().appendingPathComponent("outside-\(UUID().uuidString).json")
        try Data("x".utf8).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }

        SourceStore(directory: directory).remove(id: "../" + outside.deletingPathExtension().lastPathComponent)

        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }
}

final class RegistryTests: XCTestCase {
    func testRegistryIncludesImportedSourcesAfterMangaDex() throws {
        let custom = try definition()
        let registry = SourceRegistry.make(settings: AppSettings(), custom: [custom], builtIn: [])

        XCTAssertEqual(registry.sources.map { $0.id }, ["mangadex", "demo"])
        XCTAssertEqual(registry.source(id: "demo")?.name, "Demo")
    }

    func testDuplicatedAndReservedIDsAreIgnored() throws {
        var reserved = try definition()
        reserved.id = "mangadex"
        let first = try definition()
        var second = try definition()
        second.name = "Copia"

        let registry = SourceRegistry.make(settings: AppSettings(), custom: [reserved, first, second], builtIn: [])

        XCTAssertEqual(registry.sources.map { $0.id }, ["mangadex", "demo"])
        XCTAssertEqual(registry.source(id: "demo")?.name, "Demo")
    }

    func testUnavailableSourceFailsInsteadOfAskingAnotherSource() async {
        let source = UnavailableSource(id: "borrada")
        do {
            _ = try await source.chapters(for: Manga(id: "m", sourceID: "borrada", title: "t"))
            XCTFail("Should have failed")
        } catch {
            XCTAssertEqual(error as? SourceError, .notFound)
        }
    }
}
