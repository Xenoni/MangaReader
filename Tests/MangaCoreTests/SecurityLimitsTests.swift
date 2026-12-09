import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

/// Límites que protegen la app de fuentes importadas o sitios hostiles:
/// cabeceras, expresiones regulares y tamaño de las respuestas.
final class SecurityLimitsTests: XCTestCase {

    // MARK: - Ayudas

    private func htmlDefinition(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> SourceDefinition {
        var object: [String: Any] = [
            "id": "demo-html",
            "name": "Demo",
            "type": "html",
            "baseURL": "https://demo.example.org",
            "popular": ["url": "/popular/{page}", "list": "div.item", "id": "a@href", "title": "a"],
            "chapters": ["url": "/manga/{id}", "list": "li.chapter", "id": "a@href"],
            "pages": ["url": "/chapter/{id}", "regex": "'(https://[^']+)'"],
        ]
        change(&object)
        return try SourceDefinition.decode(JSONSerialization.data(withJSONObject: object))
    }

    private func assertInvalid(
        _ field: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ build: () throws -> SourceDefinition
    ) {
        XCTAssertThrowsError(try build(), file: file, line: line) { error in
            guard case SourceDefinitionError.invalidValue(let reported, _) = error else {
                return XCTFail("error inesperado: \(error)", file: file, line: line)
            }
            XCTAssertEqual(reported, field, file: file, line: line)
        }
    }

    // MARK: - Expresiones regulares

    func testPatternsWithNestedRepetitionAreUnsafe() {
        for pattern in ["(a+)+", "(?:.*,)*", "([^']+)*", "(\\d+){2,}", "((ab)*c)+", "(?:[a-z]+\\s?)+$"] {
            XCTAssertFalse(HTMLField.isSafePattern(pattern), pattern)
        }
    }

    func testOrdinaryPatternsAreSafe() {
        for pattern in [
            "/manga/([^/?#]+)", "Chapter ([0-9]+(?:\\.[0-9]+)?)", "(?s)var thzq=\\[(.*?)\\];",
            "'(https?://[^']+)'", "^(?!EP \\d+$)(.+)$", "<ul id=\"_listUl\"[\\s\\S]*?</ul>",
            "^(.+)/list\\?title_no=(\\d+)$", "(a|b)*", "[(+]+", "\\(a+\\)+", "(ab){2,5}",
        ] {
            XCTAssertTrue(HTMLField.isSafePattern(pattern), pattern)
        }
    }

    func testVeryLongPatternsAreUnsafe() {
        XCTAssertFalse(HTMLField.isSafePattern(String(repeating: "a", count: HTMLField.maxPatternLength + 1)))
    }

    func testEveryExampleSourcePassesTheChecks() throws {
        // Los ejemplos de docs/ usan expresiones regulares y cabeceras reales: deben seguir siendo válidos.
        let docs = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs")
        let files = try FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("ejemplo-") && $0.pathExtension == "json" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            XCTAssertNoThrow(try SourceDefinition.decode(Data(contentsOf: file)), file.lastPathComponent)
        }
    }

    func testImportRejectsUnsafePatterns() {
        assertInvalid("pages.regex") {
            try self.htmlDefinition { $0["pages"] = ["url": "/chapter/{id}", "regex": "('[^']+')+"] }
        }
        assertInvalid("popular.id") {
            try self.htmlDefinition {
                $0["popular"] = ["url": "/p", "list": "div", "id": "a@href => (.*/)*x", "title": "a"]
            }
        }
    }

    // MARK: - Cabeceras

    func testOrdinaryHeadersAreAccepted() throws {
        let definition = try htmlDefinition {
            $0["headers"] = ["Accept-Language": "es-ES,es;q=0.9", "X-Requested-With": "XMLHttpRequest"]
            $0["imageHeaders"] = ["Referer": "https://demo.example.org/"]
        }
        XCTAssertEqual(definition.headers?["Accept-Language"], "es-ES,es;q=0.9")
    }

    func testSessionAndConnectionHeadersAreRejected() {
        for name in ["Cookie", "authorization", "Host", "Content-Length"] {
            assertInvalid("headers") { try self.htmlDefinition { $0["headers"] = [name: "x"] } }
            assertInvalid("imageHeaders") { try self.htmlDefinition { $0["imageHeaders"] = [name: "x"] } }
        }
    }

    func testMalformedHeadersAreRejected() {
        assertInvalid("headers") { try self.htmlDefinition { $0["headers"] = ["X-A": "uno\r\nX-B: dos"] } }
        assertInvalid("headers") { try self.htmlDefinition { $0["headers"] = ["Con espacio": "x"] } }
        assertInvalid("headers") { try self.htmlDefinition { $0["headers"] = ["X-A:": "x"] } }
        assertInvalid("headers") {
            try self.htmlDefinition { $0["headers"] = ["X-A": String(repeating: "a", count: 1_001)] }
        }
        assertInvalid("headers") {
            try self.htmlDefinition {
                $0["headers"] = Dictionary(uniqueKeysWithValues: (0...10).map { ("X-\($0)", "x") })
            }
        }
    }

    // MARK: - Tamaño de las respuestas

    private func response(contentLength: Int?) -> URLResponse {
        HTTPURLResponse(
            url: URL(string: "https://demo.example.org/x")!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: contentLength.map { ["Content-Length": String($0)] }
        )!
    }

    func testResponseLimitsUseTheAnnouncedAndTheRealSize() {
        let small = Data(count: 10)
        XCTAssertNoThrow(try ResponseLimits.check(small, response(contentLength: nil), limit: 100))
        XCTAssertThrowsError(try ResponseLimits.check(Data(count: 101), response(contentLength: nil), limit: 100)) {
            XCTAssertEqual($0 as? SourceError, .tooLarge)
        }
        XCTAssertThrowsError(try ResponseLimits.check(small, response(contentLength: 5_000), limit: 100)) {
            XCTAssertEqual($0 as? SourceError, .tooLarge)
        }
    }

    func testSourceResponsesOverTheLimitAreDiscarded() async {
        let big = Data(count: ResponseLimits.sourceBytes + 1)
        let client = MockClient { _ in (big, 200) }
        let request = URLRequest(url: URL(string: "https://demo.example.org/popular/1")!)
        do {
            _ = try await SourceHTTP.send(request, client: client, timeout: 5)
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? SourceError, .tooLarge)
        }
    }

    func testOversizedPageImagesAreNotSaved() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dl-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let big = Data(count: ResponseLimits.pageImageBytes + 1)
        let store = DownloadStore(root: root, client: MockClient { _ in (big, 200) }, retryDelay: 0)
        let manga = Manga(id: "m1", sourceID: "demo", title: "Demo")
        let chapter = Chapter(id: "c1", mangaID: "m1", number: 1, title: nil)
        let page = Page(index: 0, url: URL(string: "https://cdn.example.org/1.jpg")!)
        do {
            try await store.download(chapter: chapter, manga: manga, pages: [page])
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? SourceError, .tooLarge)
        }
        let isDownloaded = await store.isDownloaded(chapter, of: manga)
        XCTAssertFalse(isDownloaded)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertEqual(leftovers, [])
    }
}
