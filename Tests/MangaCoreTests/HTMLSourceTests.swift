import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SwiftSoup
@testable import MangaCore

// MARK: - Páginas de prueba (web de ejemplo, con textos inventados)

private enum Pages {
    static let listing = #"""
    <div id="hot"><div class="item" data-id="1"><h3 class="title"><a href="https://mangas.example.org/manga/fuera.1">Fuera de la lista</a></h3></div></div>
    <div id="book_list">
      <div class="item" data-genre=",18,3," data-id="4792">
        <div class="media">
          <div class="wrap_img">
            <a href="https://mangas.example.org/manga/historia-de-prueba.4792">
              <picture><source srcset="https://mangas.example.org/imgs/cover/04e/18/1625c.webp" type="image/webp"><img src="https://mangas.example.org/imgs/cover/04e/18/1625c.jpg" alt="[Cover]"></picture>
            </a>
          </div>
          <div class="status completed"><i class="uk-icon-tasks"></i> Completed</div>
        </div>
        <div class="text">
          <h3 class="title"><a href="https://mangas.example.org/manga/historia-de-prueba.4792" target="_blank">Historia de prueba</a><span> - 147 chapter(s)</span></h3>
          <div class="summary uk-hidden-small">Resumen de prueba.</div>
        </div>
      </div>
      <div class="item" data-genre=",7," data-id="10797">
        <div class="media">
          <div class="wrap_img">
            <a href="https://mangas.example.org/manga/otro-titulo.10797"><img src="/imgs/cover/04e/36/39bbc.jpg" alt="[Cover]"></a>
          </div>
          <div class="status ongoing"><i class="uk-icon-tasks"></i> Ongoing</div>
        </div>
        <div class="text">
          <h3 class="title"><a href="https://mangas.example.org/manga/otro-titulo.10797">"Otro", titulo.</a></h3>
        </div>
      </div>
      <div class="item"><h3 class="title"><a href="https://mangas.example.org/enlace-roto">Sin identificador de manga</a></h3></div>
    </div>
    """#

    static let manga = #"""
    <h1 class="heading">Historia de prueba</h1>
    <div class="chapters"><table class="uk-table"><tbody>
      <tr data-jump="0"><td><div class="chapter"><a href="https://mangas.example.org/manga/historia-de-prueba.4792/c147">Chapter 147: [END]</a></div></td><td><div class="update_time">Aug-10-2018</div></td></tr>
      <tr data-jump="0"><td><div class="chapter"><a href="https://mangas.example.org/manga/historia-de-prueba.4792/c146">Chapter 146</a></div></td><td><div class="update_time">Aug-10-2018</div></td></tr>
      <tr data-jump="0"><td><div class="chapter"><a href="https://mangas.example.org/manga/historia-de-prueba.4792/c145.5">Chapter 145.5: Extra</a></div></td><td><div class="update_time">sin fecha</div></td></tr>
    </tbody></table></div>
    <div class="chapters"><div class="chapter"><a href="https://mangas.example.org/manga/historia-de-prueba.4792/c999">Chapter 999 (barra lateral)</a></div></div>
    """#

    static let chapter = #"""
    <script type="text/javascript">
      if (a != sv_checked) window.location = 'http://mangas.example.org/manga/historia-de-prueba.4792/c1'+url;
      var ytaw=['https://img.mangas.example.org/token/aaa/0.jpg',];
      var thzq=['https://img.mangas.example.org/token/aaa/0.jpg','https://img.mangas.example.org/token/bbb%3Acp6/1.jpg','http://inseguro.example.org/2.jpg',];function kxatz(){}
      var otra = ['https://fuera-del-bloque.example.org/x.jpg'];
    </script>
    """#
}

// MARK: - Ayudas

private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func add(_ value: String) { lock.lock(); storage.append(value); lock.unlock() }
    var values: [String] { lock.lock(); defer { lock.unlock() }; return storage }
}

private func exampleDefinition() throws -> SourceDefinition {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard let data = try? Data(contentsOf: root.appendingPathComponent("docs/ejemplo-html.json")) else {
        throw XCTSkip("No se encontró docs/ejemplo-html.json")
    }
    return try SourceDefinition.decode(data)
}

/// Responde con la página de prueba que corresponda a la ruta y anota cada dirección pedida.
private func site(log: RequestLog = RequestLog(), status: Int = 200) -> MockClient {
    MockClient { request in
        let url = request.url!
        log.add(url.absoluteString)
        let path = url.path
        if path == "/manga" || path.hasPrefix("/manga/page/") || path == "/" || path.hasPrefix("/page/") {
            return (Data(Pages.listing.utf8), status)
        }
        if path == "/manga/historia-de-prueba.4792" { return (Data(Pages.manga.utf8), status) }
        if path == "/manga/historia-de-prueba.4792/c147" { return (Data(Pages.chapter.utf8), status) }
        return (Data("<html></html>".utf8), 404)
    }
}

// MARK: - Campos HTML

final class HTMLFieldTests: XCTestCase {
    private func element(_ html: String) throws -> Element {
        try SwiftSoup.parse(html, "https://example.org")
    }

    func testParsePartsOfAField() {
        XCTAssertEqual(HTMLField.parse("h3.title a"), .init(selector: "h3.title a", attribute: nil, regex: nil))
        XCTAssertEqual(HTMLField.parse(".wrap_img img@src"), .init(selector: ".wrap_img img", attribute: "src", regex: nil))
        XCTAssertEqual(HTMLField.parse("@href"), .init(selector: "", attribute: "href", regex: nil))
        XCTAssertEqual(
            HTMLField.parse("a@href => /manga/([^/?#]+)"),
            .init(selector: "a", attribute: "href", regex: "/manga/([^/?#]+)")
        )
        XCTAssertEqual(
            HTMLField.parse("div.chapter a => Chapter ([0-9]+)"),
            .init(selector: "div.chapter a", attribute: nil, regex: "Chapter ([0-9]+)")
        )
    }

    func testAtSignInsideASelectorIsNotAnAttribute() {
        // «@» seguido de algo que no es un nombre de atributo se queda en el selector.
        XCTAssertEqual(HTMLField.parse("a[href$='x@y.org']").attribute, nil)
    }

    func testReadsTextAttributeAndOwnText() throws {
        let doc = try element(#"<div class="i"><a href="/x" title="T">Hola <b>mundo</b></a></div>"#)
        let item = try XCTUnwrap(try doc.select("div.i").first())

        XCTAssertEqual(HTMLField.value("a", in: item), "Hola mundo")
        XCTAssertEqual(HTMLField.value("a@href", in: item), "/x")
        XCTAssertEqual(HTMLField.value("a@title", in: item), "T")
        XCTAssertEqual(HTMLField.value("a@own", in: item), "Hola")
        XCTAssertNil(HTMLField.value("a@nope", in: item))
        XCTAssertNil(HTMLField.value("p", in: item))
    }

    func testDotAndEmptySelectorUseTheElementItself() throws {
        let doc = try element(#"<a class="c" href="/y">Texto</a>"#)
        let link = try XCTUnwrap(try doc.select("a.c").first())

        XCTAssertEqual(HTMLField.value("@href", in: link), "/y")
        XCTAssertEqual(HTMLField.value(".@href", in: link), "/y")
    }

    func testRegexKeepsTheFirstGroupAndNoMatchIsNil() throws {
        let doc = try element(#"<div class="i"><a href="https://s.org/manga/abc.12?x=1">Chapter 12.5: Extra</a></div>"#)
        let item = try XCTUnwrap(try doc.select("div.i").first())

        XCTAssertEqual(HTMLField.value("a@href => /manga/([^/?#]+)", in: item), "abc.12")
        XCTAssertEqual(HTMLField.value("a => Chapter ([0-9]+(?:\\.[0-9]+)?)", in: item), "12.5")
        XCTAssertEqual(HTMLField.value("a => Chapter [0-9.]+:\\s*(.+)", in: item), "Extra")
        XCTAssertNil(HTMLField.value("a => Volumen ([0-9]+)", in: item))
    }

    func testFirstOptionThatExistsWins() throws {
        let doc = try element(#"<div class="i"><span class="b">B</span></div>"#)
        let item = try XCTUnwrap(try doc.select("div.i").first())

        XCTAssertEqual(HTMLField.first(FieldSpec([".a", ".b"]), in: item), "B")
        XCTAssertNil(HTMLField.first(FieldSpec([".a"]), in: item))
    }

    func testExtractWithScopeIsOrderedAndWithoutRepeats() throws {
        let text = "x='https://o.org/fuera.jpg'; var a=['https://o.org/1.jpg','https://o.org/2.jpg','https://o.org/1.jpg',]; y='z'"

        let all = try HTMLField.extract(pattern: "'(https?://[^']+)'", scope: "var a=\\[(.*?)\\];", from: text)
        XCTAssertEqual(all, ["https://o.org/1.jpg", "https://o.org/2.jpg"])

        let withoutScope = try HTMLField.extract(pattern: "'(https?://[^']+)'", scope: nil, from: text)
        XCTAssertEqual(withoutScope.count, 3)
    }

    func testMissingScopeThrowsAReadableError() {
        XCTAssertThrowsError(try HTMLField.extract(pattern: "x", scope: "var nada=\\[(.*?)\\];", from: "texto")) { error in
            guard case .decoding(let message)? = error as? SourceError else { return XCTFail("Debía ser decoding") }
            XCTAssertTrue(message.contains("var nada"), message)
        }
    }

    func testPatternValidation() {
        XCTAssertTrue(HTMLField.isValidPattern("(a|b)+"))
        XCTAssertFalse(HTMLField.isValidPattern("(sin cerrar"))
    }
}

// MARK: - Validación de fuentes HTML

final class HTMLDefinitionTests: XCTestCase {
    private func change(_ edit: (inout [String: Any]) -> Void) throws -> SourceDefinition {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/ejemplo-html.json")
        guard let data = try? Data(contentsOf: url),
              var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { throw XCTSkip("No se encontró docs/ejemplo-html.json") }
        edit(&object)
        return try SourceDefinition.decode(try JSONSerialization.data(withJSONObject: object))
    }

    private func edit(_ object: inout [String: Any], _ section: String, _ body: (inout [String: Any]) -> Void) {
        var value = object[section] as? [String: Any] ?? [:]
        body(&value)
        object[section] = value
    }

    func testTheExampleIsValidAndIsHTML() throws {
        let value = try exampleDefinition()
        XCTAssertTrue(value.isHTML)
        XCTAssertEqual(value.id, "ejemplo-html")
    }

    func testListSelectorsAreRequired() {
        XCTAssertThrowsError(try change { self.edit(&$0, "popular") { $0["list"] = nil } }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .missing("popular.list"))
        }
        XCTAssertThrowsError(try change { self.edit(&$0, "chapters") { $0["list"] = "  " } }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .missing("chapters.list"))
        }
    }

    func testPagesNeedARegexOrASelector() {
        XCTAssertThrowsError(try change { self.edit(&$0, "pages") { $0["regex"] = nil; $0["list"] = nil } }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .missing("pages.list"))
        }
        XCTAssertNoThrow(try change { self.edit(&$0, "pages") { $0["regex"] = nil; $0["list"] = "img" } })
    }

    func testInvalidRegularExpressionsAreRejected() {
        XCTAssertThrowsError(try change { self.edit(&$0, "pages") { $0["regex"] = "(sin cerrar" } }) {
            guard case .invalidValue("pages.regex", _)? = $0 as? SourceDefinitionError else {
                return XCTFail("Debía ser invalidValue")
            }
        }
        XCTAssertThrowsError(try change { self.edit(&$0, "popular") { $0["id"] = "a@href => (sin cerrar" } }) {
            guard case .invalidValue("popular.id", _)? = $0 as? SourceDefinitionError else {
                return XCTFail("Debía ser invalidValue")
            }
        }
    }

    func testFirstURLMustBeHTTPS() {
        XCTAssertThrowsError(try change { self.edit(&$0, "popular") { $0["firstURL"] = "http://otro.org/x" } }) {
            XCTAssertEqual($0 as? SourceDefinitionError, .insecureURL("popular.firstURL"))
        }
    }

    func testCustomDateFormatsAreAccepted() throws {
        XCTAssertNoThrow(try change { self.edit(&$0, "chapters") { $0["dateFormat"] = "dd/MM/yyyy" } })
        XCTAssertThrowsError(try change { self.edit(&$0, "chapters") { $0["dateFormat"] = "banana" } })
    }

    func testDatePatternParsesInUTC() {
        XCTAssertEqual(
            JSONSource.parseDate("Aug-10-2018", format: "MMM-dd-yyyy"),
            Date(timeIntervalSince1970: 1_533_859_200)
        )
        XCTAssertNil(JSONSource.parseDate("sin fecha", format: "MMM-dd-yyyy"))
    }

    func testRegistryBuildsHTMLSources() throws {
        let registry = SourceRegistry.make(settings: AppSettings(), custom: [try exampleDefinition()])
        XCTAssertTrue(registry.source(id: "ejemplo-html") is HTMLSource)
    }
}

// MARK: - Fuente HTML (ejemplo-html de ejemplo)

final class HTMLSourceTests: XCTestCase {
    func testPopularReadsTheListInsideTheMainBlockOnly() async throws {
        let source = HTMLSource(definition: try exampleDefinition(), client: site())

        let list = try await source.popular(page: 1)

        XCTAssertEqual(list.map(\.id), ["historia-de-prueba.4792", "otro-titulo.10797"])   // sin la barra lateral ni el que no tiene id
        XCTAssertEqual(list[0].title, "Historia de prueba")
        XCTAssertEqual(list[0].sourceID, "ejemplo-html")
        XCTAssertEqual(list[0].coverURL?.absoluteString, "https://mangas.example.org/imgs/cover/04e/18/1625c.jpg")
        XCTAssertEqual(list[0].status, "Completed")
        XCTAssertEqual(list[0].summary, "Resumen de prueba.")
        XCTAssertEqual(list[1].title, "\"Otro\", titulo.")
        XCTAssertEqual(list[1].coverURL?.absoluteString, "https://mangas.example.org/imgs/cover/04e/36/39bbc.jpg")   // relativa
        XCTAssertNil(list[1].summary)
    }

    func testFirstPageAndNextPagesUseTheirOwnAddresses() async throws {
        let log = RequestLog()
        let source = HTMLSource(definition: try exampleDefinition(), client: site(log: log))

        _ = try await source.popular(page: 1)
        _ = try await source.popular(page: 2)
        _ = try await source.search(query: "prueba", page: 1)
        _ = try await source.search(query: "a b&c", page: 3)

        XCTAssertEqual(log.values, [
            "https://mangas.example.org/manga",
            "https://mangas.example.org/manga/page/2",
            "https://mangas.example.org/?search=prueba&search_by=book_name",
            "https://mangas.example.org/page/3?search=a%20b%26c&search_by=book_name",
        ])
    }

    func testChaptersAreReadFromTheTableAndReturnedOldestFirst() async throws {
        let source = HTMLSource(definition: try exampleDefinition(), client: site())
        let manga = Manga(id: "historia-de-prueba.4792", sourceID: "ejemplo-html", title: "Historia de prueba")

        let chapters = try await source.chapters(for: manga)

        XCTAssertEqual(chapters.map(\.id), [
            "historia-de-prueba.4792::c145.5", "historia-de-prueba.4792::c146", "historia-de-prueba.4792::c147",
        ])      // la barra lateral no cuenta
        XCTAssertEqual(chapters.map(\.number), [145.5, 146, 147])
        XCTAssertEqual(chapters.map(\.title), ["Extra", nil, "[END]"])
        XCTAssertEqual(chapters[2].mangaID, "historia-de-prueba.4792")
        XCTAssertEqual(chapters[2].publishedAt, Date(timeIntervalSince1970: 1_533_859_200))
        XCTAssertNil(chapters[0].publishedAt)
    }

    func testTheSameChapterNameInTwoMangasGetsDifferentIDs() async throws {
        // Las dos páginas de manga traen los mismos capítulos (c145.5, c146, c147).
        let source = HTMLSource(definition: try exampleDefinition(), client: MockClient.returning(Pages.manga))
        let first = try await source.chapters(for: Manga(id: "historia-de-prueba.4792", sourceID: "ejemplo-html", title: "A"))
        let second = try await source.chapters(for: Manga(id: "otro.1", sourceID: "ejemplo-html", title: "B"))

        XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: Set(second.map(\.id))))
        XCTAssertEqual(second.map(\.number), first.map(\.number))
    }

    func testPagesAskForTheSitesOwnChapterID() async throws {
        let log = RequestLog()
        let client = MockClient { request in
            log.add(request.url?.absoluteString ?? "")
            return (Data("<script>var thzq=['https://img.mangas.example.org/a/0.jpg',];</script>".utf8), 200)
        }
        let source = HTMLSource(definition: try exampleDefinition(), client: client)

        _ = try await source.pages(for: Chapter(id: "m1.9::c3", mangaID: "m1.9"))   // id nuevo
        _ = try await source.pages(for: Chapter(id: "c3", mangaID: "m1.9"))         // descarga antigua

        XCTAssertEqual(log.values, [
            "https://mangas.example.org/manga/m1.9/c3",
            "https://mangas.example.org/manga/m1.9/c3",
        ])
    }

    func testPagesComeFromTheScriptBlockOnly() async throws {
        let source = HTMLSource(definition: try exampleDefinition(), client: site())
        let chapter = Chapter(id: "c147", mangaID: "historia-de-prueba.4792")

        let pages = try await source.pages(for: chapter)

        XCTAssertEqual(pages.map(\.index), [0, 1])
        XCTAssertEqual(pages.map(\.url.absoluteString), [
            "https://img.mangas.example.org/token/aaa/0.jpg",
            "https://img.mangas.example.org/token/bbb%3Acp6/1.jpg",
        ])   // sin la dirección http ni lo que está fuera del bloque
    }

    func testPagesWithASelectorInsteadOfARegex() async throws {
        var definition = try exampleDefinition()
        definition.pages.regex = nil
        definition.pages.scope = nil
        definition.pages.list = "#imgs img"
        definition.pages.url = "/galeria"
        let html = #"<div id="imgs"><img src="https://c.example.org/1.jpg"><img src="/2.jpg"><img></div>"#
        let source = HTMLSource(definition: definition, client: MockClient.returning(html))

        let pages = try await source.pages(for: Chapter(id: "x", mangaID: "y"))

        XCTAssertEqual(pages.map(\.url.absoluteString), ["https://c.example.org/1.jpg", "https://mangas.example.org/2.jpg"])
    }

    func testChapterPageWithoutTheScriptBlockFailsClearly() async throws {
        let source = HTMLSource(definition: try exampleDefinition(), client: MockClient.returning("<html></html>"))
        do {
            _ = try await source.pages(for: Chapter(id: "c1", mangaID: "m"))
            XCTFail("Debía fallar")
        } catch let SourceError.decoding(message) {
            XCTAssertTrue(message.contains("var thzq"), message)
        }
    }

    func testBadSelectorFailsWithAReadableError() async throws {
        var definition = try exampleDefinition()
        definition.popular.list = "$$$"
        let source = HTMLSource(definition: definition, client: MockClient.returning("<html></html>"))
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Debía fallar")
        } catch let SourceError.decoding(message) {
            XCTAssertTrue(message.contains("$$$"), message)
        }
    }

    func testBlockedSiteShowsTheStatusAndAHint() async throws {
        let source = HTMLSource(definition: try exampleDefinition(), client: MockClient.returning("Just a moment...", status: 403))
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Debía fallar")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(403))
            XCTAssertTrue(error.localizedDescription.contains("bloquee"))
        }
    }

    func testSlowSiteTimesOut() async throws {
        struct HangingClient: HTTPClient {
            func data(for request: URLRequest) async throws -> (Data, URLResponse) {
                try await Task.sleep(nanoseconds: 30_000_000_000)
                throw SourceError.notFound
            }
        }
        let source = HTMLSource(definition: try exampleDefinition(), client: HangingClient(), timeout: 0.2)
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Debía fallar")
        } catch {
            XCTAssertEqual(error as? SourceError, .timeout)
        }
    }
}
