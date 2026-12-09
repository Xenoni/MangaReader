import XCTest
@testable import MangaCore

/// The demo source in docs/demo (original art, used for screenshots) must import and read correctly.
/// The app fetches it from GitHub; here every request is answered from the files in the repository.
final class DemoSourceTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static let demo = root.appendingPathComponent("docs/demo")

    private func definition() throws -> SourceDefinition {
        try SourceDefinition.decode(Data(contentsOf: Self.demo.appendingPathComponent("source.json")))
    }

    /// Maps `<baseURL>/<path>` to `docs/demo/<path>`, and fails on anything else.
    private func localFiles(base: String) -> MockClient {
        MockClient { request in
            let url = try XCTUnwrap(request.url?.absoluteString)
            guard url.hasPrefix(base + "/") else { throw URLError(.unsupportedURL) }
            let path = String(url.dropFirst(base.count + 1).prefix { $0 != "?" })
            guard let data = try? Data(contentsOf: Self.demo.appendingPathComponent(path)) else { return (Data(), 404) }
            return (data, 200)
        }
    }

    private func local(_ url: URL?, base: String) throws -> URL {
        let text = try XCTUnwrap(url?.absoluteString)
        XCTAssertTrue(text.hasPrefix(base + "/"), text)
        return Self.demo.appendingPathComponent(String(text.dropFirst(base.count + 1)))
    }

    func testTheDemoSourceReadsEverySeriesChapterAndPage() async throws {
        let definition = try definition()
        let base = definition.baseURL
        XCTAssertEqual(base, "https://raw.githubusercontent.com/Xenoni/MangaReader/main/docs/demo")
        let source = JSONSource(definition: definition, client: localFiles(base: base))

        let list = try await source.popular(page: 1)
        XCTAssertEqual(list.map(\.title), ["Night Platform", "Graphite", "Salt and Static", "The Quiet Archive"])

        var chapterCounts: [Int] = []
        for manga in list {
            XCTAssertTrue(FileManager.default.fileExists(atPath: try local(manga.coverURL, base: base).path))
            let chapters = try await source.chapters(for: manga)
            chapterCounts.append(chapters.count)
            XCTAssertEqual(chapters.first?.number, 1)
        }
        XCTAssertEqual(chapterCounts, [12, 4, 3, 2])

        let first = try await source.chapters(for: list[0])[0]
        let pages = try await source.pages(for: first)
        XCTAssertEqual(pages.count, 6)
        for page in pages {
            XCTAssertTrue(FileManager.default.fileExists(atPath: try local(page.url, base: base).path))
        }
    }

    func testTheDemoFilesStaySmall() throws {
        let files = FileManager.default.enumerator(at: Self.demo, includingPropertiesForKeys: [.fileSizeKey])!
        var total = 0
        for case let file as URL in files {
            total += try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        }
        XCTAssertLessThan(total, 600_000, "docs/demo is meant to stay light")
    }
}
