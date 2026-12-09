import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Saves covers to disk so they show offline.
///
/// Only covers of mangas you care about (library and downloads) are saved; Browse keeps loading
/// its catalogue from the internet.
///
///     <root>/<source>_<manga>.jpg
public actor CoverStore {
    private let root: URL
    private let client: HTTPClient
    /// Downloads in progress, so the same cover isn't fetched twice.
    private var inFlight: [String: Task<URL?, Never>] = [:]

    public init(root: URL, client: HTTPClient = URLSessionClient()) {
        self.root = root
        self.client = client
    }

    /// Default folder: the app's Application Support.
    public static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Covers", isDirectory: true)
    }

    // MARK: - Lookup

    /// The cover's local file, or `nil` if it isn't saved yet.
    /// Doesn't touch the network or wait for the actor, so the UI can call it.
    public nonisolated func localURL(for manga: Manga) -> URL? {
        guard let url = fileURL(for: manga),
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        return url
    }

    // MARK: - Saving

    /// Saves the cover if it wasn't saved yet and returns the local file.
    /// Returns `nil` if the manga has no cover or the download fails.
    @discardableResult
    /// - Parameter headers: headers the source requires to serve images (see `Source.imageHeaders`).
    public func cache(_ manga: Manga, headers: [String: String] = [:]) async -> URL? {
        if let existing = localURL(for: manga) { return existing }
        guard let remote = manga.coverURL, let destination = fileURL(for: manga) else { return nil }

        let key = destination.lastPathComponent
        if let running = inFlight[key] {
            return await running.value
        }

        let client = self.client
        let root = self.root
        let task = Task<URL?, Never> {
            await Self.fetch(remote, to: destination, root: root, client: client, headers: headers)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    /// Deletes the covers of mangas that are no longer in `keeping`.
    public func prune(keeping mangas: [Manga]) {
        let keep = Set(mangas.map { Self.stem(for: $0) })
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return
        }
        for entry in entries {
            let name = entry.deletingPathExtension().lastPathComponent
            if !keep.contains(name) {
                try? fm.removeItem(at: entry)
            }
        }
    }

    /// Space used by the saved covers.
    public func totalSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return 0
        }
        return entries.reduce(Int64(0)) { total, url in
            let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber
            return total + (size?.int64Value ?? 0)
        }
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Internals

    private nonisolated func fileURL(for manga: Manga) -> URL? {
        guard let remote = manga.coverURL else { return nil }
        let name = Self.stem(for: manga) + "." + Self.fileExtension(of: remote)
        return root.appendingPathComponent(name)
    }

    private static func stem(for manga: Manga) -> String {
        let raw = "\(manga.sourceID)_\(manga.id)"
        return String(raw.map { ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") ? $0 : "_" })
    }

    private static func fileExtension(of url: URL) -> String {
        let raw = url.pathExtension.lowercased()
        let isSafe = !raw.isEmpty && raw.count <= 5 && raw.allSatisfy { $0.isLetter || $0.isNumber }
        return isSafe ? raw : "jpg"
    }

    private static func fetch(
        _ remote: URL,
        to destination: URL,
        root: URL,
        client: HTTPClient,
        headers: [String: String]
    ) async -> URL? {
        do {
            var request = URLRequest(url: remote)
            request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
            for (field, value) in headers {
                request.setValue(value, forHTTPHeaderField: field)
            }
            let (data, response) = try await client.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            guard !data.isEmpty else { return nil }
            try ResponseLimits.check(data, response, limit: ResponseLimits.coverBytes)

            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            #if canImport(Darwin)
            var folder = root
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            #endif
            try data.write(to: destination, options: .atomic)
            return destination
        } catch {
            return nil
        }
    }
}
