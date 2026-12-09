import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A chapter saved on the device to read offline.
public struct DownloadedChapter: Codable, Hashable, Identifiable, Sendable {
    public var manga: Manga
    public var chapter: Chapter
    /// File names of the pages, in reading order.
    public var files: [String]
    public var sizeBytes: Int64
    public var downloadedAt: Date

    public var id: String { chapter.id }
    public var pageCount: Int { files.count }

    public init(
        manga: Manga,
        chapter: Chapter,
        files: [String],
        sizeBytes: Int64,
        downloadedAt: Date = Date()
    ) {
        self.manga = manga
        self.chapter = chapter
        self.files = files
        self.sizeBytes = sizeBytes
        self.downloadedAt = downloadedAt
    }
}

/// Saves chapters to disk. Each chapter lives in its own folder:
///
///     <root>/<source>_<chapter>/0001.jpg, 0002.jpg, ..., meta.json
///
/// A download goes into a temporary folder (`.partial-...`) first, and only moves to its final
/// place when ALL pages arrived. A dropped connection never leaves a half chapter marked as downloaded.
public actor DownloadStore {
    private let root: URL
    private let client: HTTPClient
    private let maxConcurrent: Int
    private let retryDelay: TimeInterval
    /// In-memory index. Key: the chapter's folder name.
    private var catalog: [String: DownloadedChapter] = [:]
    private var loaded = false

    /// - Parameters:
    ///   - maxConcurrent: pages downloaded at the same time within a chapter.
    ///   - retryDelay: base wait between retries of a page that failed on the network (0 = no wait).
    public init(
        root: URL,
        client: HTTPClient = URLSessionClient(),
        maxConcurrent: Int = 4,
        retryDelay: TimeInterval = 0.6
    ) {
        self.root = root
        self.client = client
        self.maxConcurrent = max(1, maxConcurrent)
        self.retryDelay = max(0, retryDelay)
    }

    /// Default folder: the app's Application Support (not shown in Files).
    public static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Downloads", isDirectory: true)
    }

    // MARK: - Lookup

    public func all() -> [DownloadedChapter] {
        loadIfNeeded()
        return catalog.values.sorted { lhs, rhs in
            if lhs.downloadedAt != rhs.downloadedAt { return lhs.downloadedAt > rhs.downloadedAt }
            return lhs.id < rhs.id
        }
    }

    public func isDownloaded(_ chapter: Chapter, of manga: Manga) -> Bool {
        loadIfNeeded()
        return catalog[Self.folderName(sourceID: manga.sourceID, chapterID: chapter.id)] != nil
    }

    /// Local pages (file URLs), or `nil` if the chapter isn't downloaded or a file is missing.
    public func localPages(for chapter: Chapter, of manga: Manga) -> [Page]? {
        loadIfNeeded()
        let name = Self.folderName(sourceID: manga.sourceID, chapterID: chapter.id)
        guard let item = catalog[name] else { return nil }
        let folder = root.appendingPathComponent(name, isDirectory: true)
        let pages = item.files.enumerated().map { entry in
            Page(index: entry.offset, url: folder.appendingPathComponent(entry.element))
        }
        let fm = FileManager.default
        guard !pages.isEmpty, pages.allSatisfy({ fm.fileExists(atPath: $0.url.path) }) else {
            return nil
        }
        return pages
    }

    public func totalSizeBytes() -> Int64 {
        loadIfNeeded()
        return catalog.values.reduce(0) { $0 + $1.sizeBytes }
    }

    // MARK: - Downloading

    /// Downloads every page of the chapter. Does nothing if it's already downloaded.
    /// - Parameter progress: called with (pages downloaded, total) after each page.
    public func download(
        chapter: Chapter,
        manga: Manga,
        pages: [Page],
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws {
        loadIfNeeded()
        let name = Self.folderName(sourceID: manga.sourceID, chapterID: chapter.id)
        if catalog[name] != nil { return }
        guard !pages.isEmpty else { throw SourceError.notFound }

        try prepareRoot()
        let fm = FileManager.default
        let temp = root.appendingPathComponent(".partial-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)

        do {
            let total = pages.count
            let client = self.client
            let limit = maxConcurrent
            let delay = retryDelay
            var files = [String](repeating: "", count: total)
            var totalBytes: Int64 = 0
            var done = 0

            // There are always `limit` pages in flight: as soon as one finishes, the next one starts
            // (waiting for a whole batch let one slow page hold up the others).
            try await withThrowingTaskGroup(of: (Int, String, Int64).self, returning: Void.self) { group in
                var next = 0
                func start(_ position: Int) {
                    let page = pages[position]
                    group.addTask {
                        try await Self.fetchPage(
                            page, position: position, client: client, into: temp, retryDelay: delay
                        )
                    }
                }
                while next < min(limit, total) {
                    start(next)
                    next += 1
                }
                for try await (position, fileName, size) in group {
                    files[position] = fileName
                    totalBytes += size
                    done += 1
                    progress?(done, total)
                    try Task.checkCancellation()
                    if next < total {
                        start(next)
                        next += 1
                    }
                }
            }

            let item = DownloadedChapter(
                manga: manga,
                chapter: chapter,
                files: files,
                sizeBytes: totalBytes
            )
            let metaData = try Self.makeEncoder().encode(item)
            try metaData.write(to: temp.appendingPathComponent("meta.json"), options: .atomic)

            let destination = root.appendingPathComponent(name, isDirectory: true)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: temp, to: destination)
            catalog[name] = item
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    // MARK: - Deleting

    public func delete(_ chapter: Chapter, of manga: Manga) {
        remove(folderName: Self.folderName(sourceID: manga.sourceID, chapterID: chapter.id))
    }

    public func delete(_ item: DownloadedChapter) {
        remove(folderName: Self.folderName(sourceID: item.manga.sourceID, chapterID: item.chapter.id))
    }

    public func deleteAll() {
        loadIfNeeded()
        for name in Array(catalog.keys) {
            remove(folderName: name)
        }
    }

    private func remove(folderName: String) {
        loadIfNeeded()
        try? FileManager.default.removeItem(at: root.appendingPathComponent(folderName, isDirectory: true))
        catalog[folderName] = nil
    }

    // MARK: - Internals

    private func prepareRoot() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #if canImport(Darwin)
        // Downloads can be fetched again: they don't need to go into the iCloud backup.
        var folder = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        #endif
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return
        }
        let decoder = Self.makeDecoder()
        for entry in entries {
            // Leftovers of an interrupted download: delete them.
            if entry.lastPathComponent.hasPrefix(".partial-") {
                try? fm.removeItem(at: entry)
                continue
            }
            guard let data = try? Data(contentsOf: entry.appendingPathComponent("meta.json")),
                  let item = try? decoder.decode(DownloadedChapter.self, from: data)
            else { continue }
            catalog[entry.lastPathComponent] = item
        }
    }

    private static func folderName(sourceID: String, chapterID: String) -> String {
        let raw = "\(sourceID)_\(chapterID)"
        return String(raw.map { ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") ? $0 : "_" })
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Downloads a page and saves it in `directory`. Returns (position, file name, bytes).
    /// Retries up to twice if it fails on the network or with a temporary server error.
    private static func fetchPage(
        _ page: Page,
        position: Int,
        client: HTTPClient,
        into directory: URL,
        retryDelay: TimeInterval
    ) async throws -> (Int, String, Int64) {
        let maxAttempts = 3
        var attempt = 1
        while true {
            do {
                return try await fetchPageOnce(page, position: position, client: client, into: directory)
            } catch {
                if error is CancellationError || Task.isCancelled { throw error }
                guard attempt < maxAttempts, isRetryable(error) else { throw error }
                if retryDelay > 0 {
                    try await Task.sleep(nanoseconds: UInt64(retryDelay * Double(attempt) * 1_000_000_000))
                }
                attempt += 1
            }
        }
    }

    /// Errors worth retrying: network, 429 and 5xx. A 403 or a 404 won't change on a retry.
    static func isRetryable(_ error: Error) -> Bool {
        if let source = error as? SourceError {
            switch source {
            case .badStatus(let code): return code == 429 || code >= 500
            case .notFound: return true   // empty response
            default: return false
            }
        }
        return error is URLError
    }

    private static func fetchPageOnce(
        _ page: Page,
        position: Int,
        client: HTTPClient,
        into directory: URL
    ) async throws -> (Int, String, Int64) {
        var request = URLRequest(url: page.url)
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
        for (field, value) in page.headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        // Without this, one stuck image would hold up the whole chapter for minutes.
        request.timeoutInterval = 30

        let (data, response) = try await client.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw SourceError.badStatus(http.statusCode)
        }
        guard !data.isEmpty else { throw SourceError.notFound }
        try ResponseLimits.check(data, response, limit: ResponseLimits.pageImageBytes)

        let rawExtension = page.url.pathExtension.lowercased()
        let isSafe = !rawExtension.isEmpty
            && rawExtension.count <= 5
            && rawExtension.allSatisfy { $0.isLetter || $0.isNumber }
        let fileExtension = isSafe ? rawExtension : "jpg"

        let number = String(position + 1)
        let padded = String(repeating: "0", count: max(0, 4 - number.count)) + number
        let fileName = "\(padded).\(fileExtension)"

        try data.write(to: directory.appendingPathComponent(fileName), options: .atomic)
        return (position, fileName, Int64(data.count))
    }
}
