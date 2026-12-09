import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

/// Páginas de ejemplo de una web que numera los episodios seguidos.
private enum GeneratedPages {
    /// Búsqueda: series Originales (con `strong.title`) y de Canvas (otra ruta).
    static let search = #"""
    <html><body>
    <ul class="webtoon_list">
      <li>
        <a href="https://tiras.example.org/es/romance/serie-uno/list?title_no=9360" class="link _card_item" data-title-no="9360" data-webtoon-type="WEBTOON">
          <div class="image_wrap"><img src="https://img.tiras.example.org/20260114_46/1768376539479qJQNb_JPEG/Thumb_Poster_9360.jpg?type=q90" width="192" height="249" alt=""></div>
          <div class="info_text"><strong class="title">Serie uno</strong><div class="author">Autora</div></div>
        </a>
      </li>
    </ul>
    <ul class="webtoon_list type_small">
      <li>
        <a href="https://tiras.example.org/es/canvas/la-serie-m%C3%A1s-larga/list?title_no=1105500" class="link _card_item" data-title-no="1105500" data-webtoon-type="CHALLENGE">
          <div class="image_wrap"><img src="https://img.tiras.example.org/20251202_291/1764644974702bA3Ga_JPEG/e7cbea52.jpg?type=q90" alt=""></div>
          <div class="info_text"><strong class="title">LA SERIE M&Aacute;S LARGA</strong></div>
        </a>
      </li>
    </ul>
    <ul class="not_a_list"><li><a href="https://tiras.example.org/es/about">Acerca de</a></li></ul>
    </body></html>
    """#

    /// Inicio: las tarjetas «grandes» (tendencias, nuevas) no traen `strong.title`: el título va en `alt`.
    static let home = #"""
    <html><body>
    <ul class="webtoon_list type_large">
      <li>
        <a href="https://tiras.example.org/es/romance/serie-tres/list?title_no=10607" class="link _trending_title_a" data-title-no="10607" data-rank="1">
          <div class="image_wrap"><img src="https://img.tiras.example.org/20260707_274/1783386175012LBytC_JPEG/8Thumb_Poster-2.jpg?type=q90" alt="Serie tres"></div>
        </a>
      </li>
    </ul>
    <ul id="daily_tab_2" role="tabpanel" class="webtoon_list _daily_tab" aria-label="Mié">
      <li>
        <a href="https://tiras.example.org/es/fantasy/serie-cuatro/list?title_no=6788" class="link _daily_title_a" data-title-no="6788">
          <div class="image_wrap"><img loading="lazy" src="https://img.tiras.example.org/20250205_127/1738719825798n1XdU_JPEG/6788.jpg?type=q90" alt="Serie cuatro"></div>
          <div class="info_text"><div class="genre">Fantasía</div><strong class="title">Serie cuatro</strong></div>
        </a>
      </li>
    </ul>
    </body></html>
    """#

    /// Una página de la lista de episodios (10 por página en la web real; aquí `size`).
    static func episodeList(_ numbers: [Int]) -> String {
        let rows = numbers.map { number -> String in
            let label = number == 1 ? "EP 0 - Prólogo" : "EP \(number - 1)"
            return #"""
            <li class="_episodeItem detail_list_item" id="episode_\#(number)" data-episode-no="\#(number)">
              <a href="https://tiras.example.org/es/romance/serie-cinco/ep-\#(number - 1)/viewer?title_no=5606&episode_no=\#(number)" class="detail_list_link">
                <span class="thmb"><img src="https://img.tiras.example.org/x.png?type=f160_151" alt="\#(label)"></span>
                <span class="subj"><span>\#(label)</span></span>
                <span class="date">30 oct. 2026</span>
                <span class="tx">#\#(number)</span>
              </a>
            </li>
            """#
        }
        return """
        <html><body>
        <a href="https://tiras.example.org/es/romance/serie-cinco/ep-0-pr%C3%B3logo/viewer?title_no=5606&episode_no=1">Primer episodio</a>
        <ul id="_listUl" class="detail_list">\(rows.joined())</ul>
        </body></html>
        """
    }

    /// El visor: primero un aviso (`warning`), luego las imágenes del episodio y, aparte, las miniaturas.
    static let viewer = #"""
    <html><body>
    <div class="viewer_img _img_viewer_area" id="_imageList">
      <img src="https://static.tiras.example.org/image/bg_transparency.png" class="_images" data-url="https://img.tiras.example.org/20220923_158/1663918521481JCa9N_PNG/5es_warning.png?type=opti">
      <img src="https://static.tiras.example.org/image/bg_transparency.png" class="_images" data-url="https://img.tiras.example.org/20260401_34/1775047704523o5vRz_JPEG/17750477044771956_Serie seis_EP_1_0001.jpg?type=q90">
      <img src="https://static.tiras.example.org/image/bg_transparency.png" class="_images" data-url="https://img.tiras.example.org/20260401_282/17750477047633QRIk_JPEG/17750477047187860_Serie seis_EP_1_0002.jpg?type=q90">
    </div>
    <ul><li><img src="https://static.tiras.example.org/image/bg_transparency.png" class="_thumbnailImages" data-url="https://img.tiras.example.org/20260401_266/thumb_1.png"></li></ul>
    </body></html>
    """#
}

private final class GeneratedLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func add(_ value: String) { lock.lock(); storage.append(value); lock.unlock() }
    var values: [String] { lock.lock(); defer { lock.unlock() }; return storage }
}

private func generatedDefinition() throws -> SourceDefinition {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard let data = try? Data(contentsOf: root.appendingPathComponent("docs/ejemplo-html-generado.json")) else {
        throw XCTSkip("No se encontró docs/ejemplo-html-generado.json")
    }
    return try SourceDefinition.decode(data)
}

/// Un sitio con `total` episodios (1…total), `size` por página y el más nuevo primero. Como la web real,
/// una página que no existe devuelve la última.
private func generatedSite(total: Int, size: Int, log: GeneratedLog = GeneratedLog()) -> MockClient {
    let lastPage = (total + size - 1) / size
    return MockClient { request in
        let url = request.url!
        log.add(url.absoluteString)
        switch url.path {
        case "/es/", "/es":
            return (Data(GeneratedPages.home.utf8), 200)
        case "/es/search":
            return (Data(GeneratedPages.search.utf8), 200)
        case "/es/romance/serie-cinco/list":
            let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "page" }?.value.flatMap(Int.init) ?? 1
            let shown = min(max(page, 1), lastPage)
            let newest = total - (shown - 1) * size
            let numbers = Array(stride(from: newest, to: max(newest - size, 0), by: -1))
            return (Data(GeneratedPages.episodeList(numbers).utf8), 200)
        case "/es/romance/serie-seis/ep-1/viewer":
            return (Data(GeneratedPages.viewer.utf8), 200)
        default:
            return (Data("<html></html>".utf8), 404)
        }
    }
}

/// La misma fuente, pero sin la lista generada: obliga a recorrer las páginas de capítulos.
private func crawlingDefinition() throws -> SourceDefinition {
    var definition = try generatedDefinition()
    definition.chapters.generate = nil
    definition.chapters.count = nil
    return definition
}

private let generatedManga = Manga(
    id: "romance/serie-cinco/list?title_no=5606",
    sourceID: "ejemplo-generado",
    title: "Serie cinco"
)

final class GeneratedChaptersTests: XCTestCase {
    func testTheExampleIsValid() throws {
        let definition = try generatedDefinition()
        XCTAssertTrue(definition.isHTML)
        XCTAssertEqual(definition.chapters.paged, true)
        XCTAssertEqual(definition.imageHeaders, ["Referer": "https://tiras.example.org/"])
    }

    func testSearchReadsOriginalsAndCanvasWithThePathAsID() async throws {
        let log = GeneratedLog()
        let source = HTMLSource(definition: try generatedDefinition(), client: generatedSite(total: 5, size: 5, log: log))

        let list = try await source.search(query: "amor", page: 1)

        XCTAssertEqual(list.map(\.id), [
            "romance/serie-uno/list?title_no=9360",
            "canvas/la-serie-m%C3%A1s-larga/list?title_no=1105500",
        ])
        XCTAssertEqual(list.map(\.title), ["Serie uno", "LA SERIE MÁS LARGA"])
        XCTAssertEqual(
            list[0].coverURL?.absoluteString,
            "https://img.tiras.example.org/20260114_46/1768376539479qJQNb_JPEG/Thumb_Poster_9360.jpg?type=q90"
        )
        XCTAssertEqual(log.values, ["https://tiras.example.org/es/search?keyword=amor"])
    }

    func testPopularReadsTheHomeAndFallsBackToTheImageAltForTheTitle() async throws {
        let source = HTMLSource(definition: try generatedDefinition(), client: generatedSite(total: 5, size: 5))

        let list = try await source.popular(page: 1)

        XCTAssertEqual(list.map(\.title), ["Serie tres", "Serie cuatro"])
        XCTAssertEqual(list.map(\.id), [
            "romance/serie-tres/list?title_no=10607",
            "fantasy/serie-cuatro/list?title_no=6788",
        ])
    }

    func testChaptersAreCollectedFromEveryPageOldestFirst() async throws {
        let log = GeneratedLog()
        // 14 episodios de 3 en 3: 5 páginas reales; se piden en lotes de 4, así que hacen falta dos lotes.
        let source = HTMLSource(definition: try crawlingDefinition(), client: generatedSite(total: 14, size: 3, log: log))

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(chapters.map(\.number), (1...14).map { Double($0) as Double? })
        XCTAssertEqual(Set(chapters.map(\.id)).count, 14)
        let pagesAsked = log.values.compactMap { URLComponents(string: $0)?.queryItems?.first { $0.name == "page" }?.value }
        XCTAssertEqual(pagesAsked.compactMap(Int.init).sorted(), Array(1...8))   // se corta tras el lote que repite
    }

    func testAShortSeriesStopsAfterTheFirstBatch() async throws {
        let log = GeneratedLog()
        let source = HTMLSource(definition: try crawlingDefinition(), client: generatedSite(total: 5, size: 10, log: log))

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(chapters.count, 5)
        XCTAssertEqual(log.values.count, HTMLSource.chapterBatchSize)
    }

    func testChapterLabelsBecomeTitlesOnlyWhenTheyAreNotPlainEpisodeNumbers() async throws {
        let source = HTMLSource(definition: try crawlingDefinition(), client: generatedSite(total: 3, size: 10))

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(chapters.map(\.displayName), ["Cap. 1 – EP 0 - Prólogo", "Cap. 2", "Cap. 3"])
    }

    func testChapterIDsKeepTheSitesOwnQueryAndAreNamespaced() async throws {
        let source = HTMLSource(definition: try crawlingDefinition(), client: generatedSite(total: 2, size: 10))

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(
            chapters.last?.id,
            "romance/serie-cinco/list?title_no=5606::romance/serie-cinco/ep-1/viewer?title_no=5606&episode_no=2"
        )
    }

    func testPagesSkipTheWarningImageAndCarryTheReferer() async throws {
        let log = GeneratedLog()
        let source = HTMLSource(definition: try generatedDefinition(), client: generatedSite(total: 2, size: 10, log: log))
        let manga = Manga(id: "romance/serie-seis/list?title_no=9993", sourceID: "ejemplo-generado", title: "Serie seis")
        let chapter = Chapter(
            id: SourceHTTP.chapterID(raw: "romance/serie-seis/ep-1/viewer?title_no=9993&episode_no=1", mangaID: manga.id),
            mangaID: manga.id
        )

        let pages = try await source.pages(for: chapter)

        XCTAssertEqual(pages.map(\.url.lastPathComponent), [
            "17750477044771956_Serie seis_EP_1_0001.jpg",
            "17750477047187860_Serie seis_EP_1_0002.jpg",
        ])
        XCTAssertEqual(pages.map(\.index), [0, 1])
        XCTAssertEqual(pages[0].headers, ["Referer": "https://tiras.example.org/"])
        XCTAssertEqual(log.values, ["https://tiras.example.org/es/romance/serie-seis/ep-1/viewer?title_no=9993&episode_no=1"])
    }

    func testASeriesRepeatedInSeveralSectionsAppearsOnce() async throws {
        let twice = GeneratedPages.home + GeneratedPages.home
        let source = HTMLSource(
            definition: try generatedDefinition(),
            client: MockClient { _ in (Data(twice.utf8), 200) }
        )

        let list = try await source.popular(page: 1)

        XCTAssertEqual(list.map(\.title), ["Serie tres", "Serie cuatro"])
    }

    func testTheChaptersScopeLimitsWhatIsParsedAndAMissingBlockMeansNoChapters() async throws {
        var definition = try generatedDefinition()
        XCTAssertNotNil(definition.chapters.scope)
        let source = HTMLSource(definition: definition, client: generatedSite(total: 3, size: 10))
        let all = try await source.chapters(for: generatedManga)
        XCTAssertEqual(all.count, 3)

        definition.chapters.scope = "<ul id=\"no-existe\"[\\s\\S]*?</ul>"
        let empty = HTMLSource(definition: definition, client: generatedSite(total: 3, size: 10))
        let chapters = try await empty.chapters(for: generatedManga)

        XCTAssertTrue(chapters.isEmpty)
    }

    func testATemporaryFailureOnOnePageIsRetriedInsteadOfLosingTheWholeList() async throws {
        let failures = GeneratedLog()
        let inner = generatedSite(total: 6, size: 3)
        let client = MockClient { request in
            if request.url?.query?.contains("page=2") == true, failures.values.isEmpty {
                failures.add("fallo")
                return (Data(), 503)
            }
            return try inner.handler(request)
        }
        let source = HTMLSource(definition: try crawlingDefinition(), client: client)

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(chapters.count, 6)
        XCTAssertEqual(failures.values.count, 1)
    }

    func testPermanentErrorsAreNotRetried() async throws {
        let calls = GeneratedLog()
        let client = MockClient { request in
            calls.add(request.url?.absoluteString ?? "")
            return (Data(), 404)
        }
        let source = HTMLSource(definition: try generatedDefinition(), client: client)

        do {
            _ = try await source.chapters(for: generatedManga)
            XCTFail("Debía fallar")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(404))
        }
        XCTAssertLessThanOrEqual(calls.values.count, HTMLSource.chapterBatchSize)   // un solo lote, sin reintentos
    }

    func testChaptersAreGeneratedFromTheTotalWithASingleRequest() async throws {
        let log = GeneratedLog()
        // 270 episodios serían 27 páginas; con el total de la primera basta una petición.
        let source = HTMLSource(definition: try generatedDefinition(), client: generatedSite(total: 270, size: 10, log: log))

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(chapters.count, 270)
        XCTAssertEqual(chapters.first?.number, 1)
        XCTAssertEqual(chapters.last?.number, 270)
        XCTAssertEqual(
            chapters[2].id,
            "romance/serie-cinco/list?title_no=5606::romance/serie-cinco/ep-3/viewer?title_no=5606&episode_no=3"
        )
        XCTAssertEqual(log.values.count, 1)
    }

    func testWithoutAReadableTotalItFallsBackToCrawlingThePages() async throws {
        var definition = try generatedDefinition()
        definition.chapters.count = "#no-existe@data-episode-no"
        let log = GeneratedLog()
        let source = HTMLSource(definition: definition, client: generatedSite(total: 14, size: 3, log: log))

        let chapters = try await source.chapters(for: generatedManga)

        XCTAssertEqual(chapters.count, 14)
        XCTAssertGreaterThan(log.values.count, 1)
    }

    func testAMangaIDThatDoesNotFitThePatternFallsBackToCrawling() async throws {
        let log = GeneratedLog()
        let source = HTMLSource(definition: try generatedDefinition(), client: generatedSite(total: 4, size: 10, log: log))
        // La web real no devuelve 404 aquí, así que el sitio de prueba sirve la misma lista.
        let odd = Manga(id: "romance/serie-cinco/list?title_no=5606&x=1", sourceID: "ejemplo-generado", title: "T")

        let chapters = try await source.chapters(for: odd)

        XCTAssertEqual(chapters.count, 4)
        XCTAssertGreaterThan(log.values.count, 1)    // se recorrieron las páginas
    }

    func testGenerateNeedsACountAnIdWithNAndAValidPattern() throws {
        var definition = try generatedDefinition()
        definition.chapters.count = nil
        XCTAssertThrowsError(try definition.validate())

        definition = try generatedDefinition()
        definition.chapters.generate = ChapterGenerator(match: "(", id: "x{n}")
        XCTAssertThrowsError(try definition.validate())

        definition = try generatedDefinition()
        definition.chapters.generate = ChapterGenerator(match: ".*", id: "sin-numero")
        XCTAssertThrowsError(try definition.validate())
    }

    func testAnInvalidScopeIsRejected() throws {
        var definition = try generatedDefinition()
        definition.chapters.scope = "(sin cerrar"
        XCTAssertThrowsError(try definition.validate())

        definition = try generatedDefinition()
        definition.popular.scope = "[abc"
        XCTAssertThrowsError(try definition.validate())
    }

    func testPagedChaptersNeedAPagePlaceholder() throws {
        var definition = try generatedDefinition()
        definition.chapters.url = "/es/{idRaw}"
        XCTAssertThrowsError(try definition.validate())
    }

    func testGeneratedChaptersAreOnlyForHTMLSources() throws {
        var definition = try generatedDefinition()
        definition.type = "json"
        XCTAssertThrowsError(try definition.validate())
    }
}
