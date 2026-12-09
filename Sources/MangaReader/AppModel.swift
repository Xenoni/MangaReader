#if canImport(SwiftUI)
import SwiftUI
import MangaCore

/// State of a queued or running download.
struct DownloadProgress: Equatable {
    var label: String
    var fraction: Double
}

/// The app's main tabs.
enum AppTab: Hashable {
    case library, browse, downloads, settings
}

/// The app's global state: sources, library and downloads.
@MainActor
final class AppModel: ObservableObject {
    private let settingsStore = SettingsStore(fileURL: SettingsStore.defaultFileURL())
    private let sourceStore = SourceStore(directory: SourceStore.defaultDirectory())
    let library = LibraryStore(fileURL: LibraryStore.defaultFileURL())
    let downloads = DownloadStore(root: DownloadStore.defaultRoot())
    let covers = CoverStore(root: CoverStore.defaultRoot())
    private let background = BackgroundDownloads.shared
    private let notifier = DownloadNotifier.shared

    /// User preferences (saved automatically when changed).
    @Published private(set) var settings: AppSettings
    /// Sources you imported (.json files).
    @Published private(set) var customSources: [SourceDefinition]
    /// Sources set up from the settings. Rebuilt when languages or quality change.
    @Published private(set) var registry: SourceRegistry
    /// Goes up each time `registry` is rebuilt, so screens reload.
    @Published private(set) var registryVersion = 0
    @Published private(set) var libraryEntries: [LibraryEntry] = []
    /// IDs of chapters already saved on the iPhone.
    @Published private(set) var downloadedIDs: Set<String> = []
    /// Chapters queued or downloading (key: chapter ID).
    @Published private(set) var downloading: [String: DownloadProgress] = [:]
    /// Message of the last download error; the UI shows it and clears it.
    @Published var downloadError: String?
    /// Visible tab. Lets other screens jump to Browse.
    @Published var selectedTab: AppTab = .library
    /// Set so Browse opens the keyboard as soon as it appears.
    @Published var focusSearch = false
    /// Goes up each time a new cover is saved, so views reload it.
    @Published private(set) var coverVersion = 0

    private var queue: [(chapter: Chapter, manga: Manga)] = []
    private var downloadTasks: [String: Task<Void, Never>] = [:]
    /// How many chapters download at once (each already downloads several pages in parallel).
    private var maxParallelChapters: Int { settings.parallelChapters }
    /// Count of the current batch, for the overall progress (background).
    private var batch = DownloadBatch()

    init() {
        let loaded = SettingsStore(fileURL: SettingsStore.defaultFileURL()).load()
        let store = SourceStore(directory: SourceStore.defaultDirectory())
        // Deletes imported copies of sources that are now included (today only MangaDex).
        store.purgeBuiltIns()
        let custom = store.list()
        settings = loaded
        customSources = custom
        registry = SourceRegistry.make(settings: loaded, custom: custom)
        Task {
            await refreshLibrary()
            await refreshDownloads()
            await refreshLibraryMetadata()
            await syncCovers()
        }
    }

    /// Turned-on sources: the ones offered in Browse.
    var enabledSources: [any Source] {
        registry.enabledSources(disabled: settings.disabledSourceIDs)
    }

    /// Source chosen in Browse. If it's no longer on, the first one that is;
    /// `nil` if you turned them all off.
    var source: (any Source)? {
        let active = enabledSources
        return active.first { $0.id == settings.selectedSourceID } ?? active.first
    }

    func isSourceEnabled(_ id: String) -> Bool {
        settings.isSourceEnabled(id)
    }

    /// Turns a source on or off in Browse. What you saved from it is left alone.
    func setSource(_ id: String, enabled: Bool) {
        updateSettings { settings in
            settings.disabledSourceIDs.removeAll { $0 == id }
            if !enabled { settings.disabledSourceIDs.append(id) }
        }
    }

    /// The manga's source. If it no longer exists (an import you removed), fails with a clear error
    /// instead of asking another source with identifiers that aren't its own.
    func source(for manga: Manga) -> any Source {
        registry.source(id: manga.sourceID) ?? UnavailableSource(id: manga.sourceID)
    }

    /// Headers this manga's source requires to serve its images (almost always none).
    func imageHeaders(for manga: Manga) -> [String: String] {
        source(for: manga).imageHeaders
    }

    // MARK: - Imported sources

    /// Reads and validates a source without saving it. If it would replace another (`needsConfirmation`),
    /// the UI asks before calling `confirmImport`.
    func prepareImport(data: Data) throws -> SourceImport {
        try sourceStore.prepare(data)
    }

    /// Downloads a definition from an https link and validates it, without saving it.
    func prepareImport(from url: URL) async throws -> SourceImport {
        guard url.scheme?.lowercased() == "https" else {
            throw SourceDefinitionError.insecureURL(L("link"))
        }
        var request = URLRequest(url: url)
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSessionClient().data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw SourceError.badStatus(http.statusCode)
        }
        return try prepareImport(data: data)   // decode rejects files over 200 KB
    }

    /// Saves an already validated source (and confirmed, if it replaces another).
    @discardableResult
    func confirmImport(_ pending: SourceImport) throws -> SourceDefinition {
        let definition = try sourceStore.save(pending)
        customSources = sourceStore.list()
        rebuildRegistry()
        return definition
    }

    /// Removes an imported source. What you saved from it (library, downloads) is kept,
    /// but can't be opened until you import it again.
    func removeSource(id: String) {
        sourceStore.remove(id: id)
        customSources = sourceStore.list()
        updateSettings { settings in
            settings.disabledSourceIDs.removeAll { $0 == id }
            if settings.selectedSourceID == id { settings.selectedSourceID = "mangadex" }
        }
        rebuildRegistry()
    }

    private func rebuildRegistry() {
        registry = SourceRegistry.make(settings: settings, custom: customSources)
        registryVersion += 1
    }

    // MARK: - Titles

    /// The manga's title in the chosen title language, or the source's main title.
    func title(of manga: Manga) -> String {
        var shown = manga
        // Old copies (e.g. in Downloads) have no alternative titles: take them from the library.
        if shown.altTitles == nil,
           let saved = libraryEntries.first(where: { $0.manga.id == manga.id && $0.manga.sourceID == manga.sourceID }) {
            shown.altTitles = saved.manga.altTitles
        }
        return shown.displayTitle(.auto)
    }

    /// Fills in, once per manga, the titles in other languages of what is already
    /// in the library (saved before they existed).
    private func refreshLibraryMetadata() async {
        let pending = libraryEntries.map(\.manga).filter { $0.altTitles == nil }
        guard !pending.isEmpty else { return }
        for source in registry.sources {
            let mine = pending.filter { $0.sourceID == source.id }
            guard !mine.isEmpty, let updated = try? await source.details(for: mine) else { continue }
            for manga in updated {
                await library.updateMetadata(manga)
            }
        }
        await refreshLibrary()
    }

    // MARK: - Settings

    /// Applies a settings change, saves it and rebuilds the sources if needed.
    func updateSettings(_ change: (inout AppSettings) -> Void) {
        var updated = settings
        change(&updated)
        updated = updated.sanitized()
        guard updated != settings else { return }

        let old = settings
        settings = updated
        settingsStore.save(updated)

        if old.useDataSaver != updated.useDataSaver {
            rebuildRegistry()
        }
        if updated.parallelChapters > old.parallelChapters {
            pumpDownloads()
        }
    }

    // MARK: - Chapter language

    /// The language you chose for this manga, if any.
    func chapterLanguage(for manga: Manga) -> String? {
        settings.mangaChapterLanguages[AppSettings.languageKey(sourceID: manga.sourceID, mangaID: manga.id)]
    }

    func setChapterLanguage(_ code: String, for manga: Manga) {
        updateSettings {
            $0.mangaChapterLanguages[AppSettings.languageKey(sourceID: manga.sourceID, mangaID: manga.id)] = code
        }
    }

    // MARK: - Navigation

    /// Goes to the Browse tab and opens the keyboard in the search bar.
    func openSearch() {
        focusSearch = true
        selectedTab = .browse
    }

    // MARK: - Library

    func refreshLibrary() async {
        libraryEntries = await library.all()
    }

    func isInLibrary(_ manga: Manga) -> Bool {
        libraryEntries.contains { $0.manga.id == manga.id && $0.manga.sourceID == manga.sourceID }
    }

    func readChapterIDs(for manga: Manga) -> Set<String> {
        libraryEntries
            .first { $0.manga.id == manga.id && $0.manga.sourceID == manga.sourceID }?
            .readChapterIDs ?? []
    }

    func toggleLibrary(_ manga: Manga) async {
        if await library.contains(manga) {
            await library.remove(manga)
        } else {
            await library.add(manga)
            await cacheCover(of: manga)
        }
        await refreshLibrary()
    }

    /// Only saves progress for mangas in the library.
    func markRead(_ chapter: Chapter, in manga: Manga) async {
        await library.markRead(chapter, in: manga)
        await refreshLibrary()
    }

    // MARK: - Covers

    /// Saves the cover to show it offline.
    func cacheCover(of manga: Manga) async {
        if await covers.cache(manga, headers: imageHeaders(for: manga)) != nil {
            coverVersion += 1
        }
    }

    /// On launch: downloads missing covers of the library and downloads,
    /// and deletes those of mangas in neither.
    private func syncCovers() async {
        var seen = Set<String>()
        var wanted: [Manga] = []
        let downloaded = await downloads.all().map(\.manga)
        for manga in libraryEntries.map(\.manga) + downloaded {
            if seen.insert("\(manga.sourceID)/\(manga.id)").inserted {
                wanted.append(manga)
            }
        }
        await covers.prune(keeping: wanted)
        for manga in wanted {
            await cacheCover(of: manga)
        }
    }

    // MARK: - Downloads

    func refreshDownloads() async {
        let items = await downloads.all()
        downloadedIDs = Set(items.map(\.id))
    }

    func isDownloaded(_ chapter: Chapter) -> Bool {
        downloadedIDs.contains(chapter.id)
    }

    /// A manga's downloaded chapters, in ascending order. Used to read offline.
    func downloadedChapters(for manga: Manga) async -> [Chapter] {
        let items = await downloads.all()
        return items
            .filter { $0.manga.id == manga.id && $0.manga.sourceID == manga.sourceID }
            .map(\.chapter)
            .sorted { ($0.number ?? 0) < ($1.number ?? 0) }
    }

    func enqueueDownloads(_ chapters: [Chapter], of manga: Manga) {
        for chapter in chapters {
            enqueueDownload(chapter, of: manga)
        }
    }

    func enqueueDownload(_ chapter: Chapter, of manga: Manga) {
        guard downloading[chapter.id] == nil, !downloadedIDs.contains(chapter.id) else { return }
        downloading[chapter.id] = DownloadProgress(
            label: "\(title(of: manga)) · \(chapter.displayName)",
            fraction: 0
        )
        queue.append((chapter: chapter, manga: manga))
        batch.add()
        notifier.requestAuthorizationIfNeeded()
        background.begin(subtitle: title(of: manga))
        publishProgress()
        pumpDownloads()
    }

    func cancelDownload(_ chapterID: String) {
        if let index = queue.firstIndex(where: { $0.chapter.id == chapterID }) {
            queue.remove(at: index)
            downloading[chapterID] = nil
            batch.complete(.cancelled)
            finishBatchIfDone()
        } else {
            downloadTasks[chapterID]?.cancel()
        }
    }

    func deleteDownload(_ chapter: Chapter, of manga: Manga) async {
        await downloads.delete(chapter, of: manga)
        await refreshDownloads()
    }

    func deleteDownload(_ item: DownloadedChapter) async {
        await downloads.delete(item)
        await refreshDownloads()
    }

    /// Cancels everything queued or downloading.
    func cancelAllDownloads() {
        for id in Array(downloading.keys) {
            cancelDownload(id)
        }
    }

    /// Deletes several downloaded chapters at once.
    func deleteDownloads(_ items: [DownloadedChapter]) async {
        for item in items {
            await downloads.delete(item)
        }
        await refreshDownloads()
    }

    func deleteAllDownloads() async {
        await downloads.deleteAll()
        await refreshDownloads()
    }

    /// Starts queued jobs while there is room.
    private func pumpDownloads() {
        while downloadTasks.count < maxParallelChapters, !queue.isEmpty {
            let job = queue.removeFirst()
            downloadTasks[job.chapter.id] = Task { [weak self] in
                await self?.runDownload(job.chapter, job.manga)
            }
        }
    }

    private func runDownload(_ chapter: Chapter, _ manga: Manga) async {
        var outcome = DownloadBatch.Outcome.succeeded
        do {
            let pages = try await source(for: manga).pages(for: chapter)
            try await downloads.download(chapter: chapter, manga: manga, pages: pages) { [weak self] done, total in
                Task { @MainActor in
                    self?.downloading[chapter.id]?.fraction = total > 0 ? Double(done) / Double(total) : 0
                    self?.publishProgress()
                }
            }
        } catch {
            if Task.isCancelled || error is CancellationError {
                outcome = .cancelled
            } else {
                outcome = .failed
                downloadError = L("Couldn't download %1$@: %2$@", chapter.displayName, error.localizedDescription)
            }
        }
        downloading[chapter.id] = nil
        downloadTasks[chapter.id] = nil
        batch.complete(outcome)
        await cacheCover(of: manga)
        await refreshDownloads()
        finishBatchIfDone()
        pumpDownloads()
    }

    /// Sends the overall progress to the system (background progress bar).
    private func publishProgress() {
        background.update(
            fraction: batch.fraction(inFlight: downloading.values.map(\.fraction)),
            remaining: batch.remaining
        )
        notifier.setBadge(batch.remaining)
    }

    private func finishBatchIfDone() {
        if downloading.isEmpty {
            let summary = batch.summary
            batch.reset()
            background.finish()
            notifier.batchFinished(summary: summary)
        } else {
            publishProgress()
        }
    }
}
#endif
