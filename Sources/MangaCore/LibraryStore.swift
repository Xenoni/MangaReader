import Foundation

/// Una entrada de la biblioteca: el manga guardado y su progreso de lectura.
public struct LibraryEntry: Codable, Hashable, Identifiable, Sendable {
    public var manga: Manga
    public var readChapterIDs: Set<String>
    public var lastReadChapterID: String?
    public var addedAt: Date

    public var id: String { "\(manga.sourceID):\(manga.id)" }

    public init(
        manga: Manga,
        readChapterIDs: Set<String> = [],
        lastReadChapterID: String? = nil,
        addedAt: Date = Date()
    ) {
        self.manga = manga
        self.readChapterIDs = readChapterIDs
        self.lastReadChapterID = lastReadChapterID
        self.addedAt = addedAt
    }
}

/// Biblioteca persistida en un archivo JSON. Simple y suficiente para uso personal.
public actor LibraryStore {
    private let fileURL: URL
    private var entries: [String: LibraryEntry] = [:]
    private var loaded = false

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Ubicación por defecto: carpeta Documents de la app.
    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("library.json")
    }

    public func all() -> [LibraryEntry] {
        loadIfNeeded()
        return entries.values.sorted { $0.addedAt > $1.addedAt }
    }

    public func contains(_ manga: Manga) -> Bool {
        loadIfNeeded()
        return entries[Self.key(for: manga)] != nil
    }

    public func entry(for manga: Manga) -> LibraryEntry? {
        loadIfNeeded()
        return entries[Self.key(for: manga)]
    }

    public func add(_ manga: Manga) {
        loadIfNeeded()
        let key = Self.key(for: manga)
        guard entries[key] == nil else { return }
        entries[key] = LibraryEntry(manga: manga)
        save()
    }

    /// Actualiza los datos del manga (título, portada...) conservando el progreso de lectura.
    public func updateMetadata(_ manga: Manga) {
        loadIfNeeded()
        let key = Self.key(for: manga)
        guard var entry = entries[key] else { return }
        entry.manga = manga
        entries[key] = entry
        save()
    }

    public func remove(_ manga: Manga) {
        loadIfNeeded()
        entries[Self.key(for: manga)] = nil
        save()
    }

    public func markRead(_ chapter: Chapter, in manga: Manga) {
        loadIfNeeded()
        let key = Self.key(for: manga)
        guard var entry = entries[key] else { return }
        entry.readChapterIDs.insert(chapter.id)
        entry.lastReadChapterID = chapter.id
        entries[key] = entry
        save()
    }

    // MARK: - Persistencia

    private static func key(for manga: Manga) -> String {
        "\(manga.sourceID):\(manga.id)"
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([LibraryEntry].self, from: data)
        else { return }
        entries = Dictionary(decoded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Array(entries.values)) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
