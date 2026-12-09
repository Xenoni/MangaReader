#if canImport(SwiftUI)
import SwiftUI
import MangaCore

/// Estado de una descarga en cola o en curso.
struct DownloadProgress: Equatable {
    var label: String
    var fraction: Double
}

/// Pestañas principales de la app.
enum AppTab: Hashable {
    case library, browse, downloads, settings
}

/// Estado global de la app: fuentes, biblioteca y descargas.
@MainActor
final class AppModel: ObservableObject {
    private let settingsStore = SettingsStore(fileURL: SettingsStore.defaultFileURL())
    private let sourceStore = SourceStore(directory: SourceStore.defaultDirectory())
    let library = LibraryStore(fileURL: LibraryStore.defaultFileURL())
    let downloads = DownloadStore(root: DownloadStore.defaultRoot())
    let covers = CoverStore(root: CoverStore.defaultRoot())
    private let background = BackgroundDownloads.shared
    private let notifier = DownloadNotifier.shared

    /// Preferencias del usuario (se guardan solas al cambiarlas).
    @Published private(set) var settings: AppSettings
    /// Fuentes que importaste (archivos .json).
    @Published private(set) var customSources: [SourceDefinition]
    /// Fuentes configuradas según los ajustes. Se reconstruye al cambiar idiomas o calidad.
    @Published private(set) var registry: SourceRegistry
    /// Sube cada vez que se reconstruye `registry`, para que las pantallas recarguen.
    @Published private(set) var registryVersion = 0
    @Published private(set) var libraryEntries: [LibraryEntry] = []
    /// IDs de los capítulos que ya están guardados en el iPhone.
    @Published private(set) var downloadedIDs: Set<String> = []
    /// Capítulos en cola o descargándose (clave: ID del capítulo).
    @Published private(set) var downloading: [String: DownloadProgress] = [:]
    /// Mensaje del último error de descarga; la interfaz lo muestra y lo borra.
    @Published var downloadError: String?
    /// Pestaña visible. Permite saltar a Buscar desde otras pantallas.
    @Published var selectedTab: AppTab = .library
    /// Se activa para que Buscar abra el teclado en cuanto aparezca.
    @Published var focusSearch = false
    /// Sube cada vez que se guarda una portada nueva, para que las vistas la recarguen.
    @Published private(set) var coverVersion = 0

    private var queue: [(chapter: Chapter, manga: Manga)] = []
    private var downloadTasks: [String: Task<Void, Never>] = [:]
    /// Cuántos capítulos se bajan a la vez (cada uno ya baja varias páginas en paralelo).
    private var maxParallelChapters: Int { settings.parallelChapters }
    /// Cuenta de la tanda actual, para el progreso global (segundo plano).
    private var batch = DownloadBatch()

    init() {
        let loaded = SettingsStore(fileURL: SettingsStore.defaultFileURL()).load()
        let store = SourceStore(directory: SourceStore.defaultDirectory())
        // Borra copias importadas de fuentes que ahora vienen incluidas (hoy solo MangaDex).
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

    /// Fuentes activas: las que se ofrecen en Buscar.
    var enabledSources: [any Source] {
        registry.enabledSources(disabled: settings.disabledSourceIDs)
    }

    /// Fuente elegida en Buscar. Si ya no está activa se usa la primera que lo esté;
    /// `nil` si desactivaste todas.
    var source: (any Source)? {
        let active = enabledSources
        return active.first { $0.id == settings.selectedSourceID } ?? active.first
    }

    func isSourceEnabled(_ id: String) -> Bool {
        settings.isSourceEnabled(id)
    }

    /// Activa o desactiva una fuente en Buscar. Lo que guardaste de ella no se toca.
    func setSource(_ id: String, enabled: Bool) {
        updateSettings { settings in
            settings.disabledSourceIDs.removeAll { $0 == id }
            if !enabled { settings.disabledSourceIDs.append(id) }
        }
    }

    /// La fuente del manga. Si ya no existe (una importada que quitaste), falla con un error claro
    /// en vez de preguntarle a otra fuente con identificadores que no son suyos.
    func source(for manga: Manga) -> any Source {
        registry.source(id: manga.sourceID) ?? UnavailableSource(id: manga.sourceID)
    }

    /// Cabeceras que exige la fuente de este manga para servir sus imágenes (casi siempre ninguna).
    func imageHeaders(for manga: Manga) -> [String: String] {
        source(for: manga).imageHeaders
    }

    // MARK: - Fuentes importadas

    /// Lee y valida una fuente sin guardarla. Si reemplazaría a otra (`needsConfirmation`), la interfaz
    /// pregunta antes de llamar a `confirmImport`.
    func prepareImport(data: Data) throws -> SourceImport {
        try sourceStore.prepare(data)
    }

    /// Descarga una definición desde un enlace https y la valida, sin guardarla.
    func prepareImport(from url: URL) async throws -> SourceImport {
        guard url.scheme?.lowercased() == "https" else {
            throw SourceDefinitionError.insecureURL("enlace")
        }
        var request = URLRequest(url: url)
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSessionClient().data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw SourceError.badStatus(http.statusCode)
        }
        return try prepareImport(data: data)   // decode rechaza los archivos de más de 200 KB
    }

    /// Guarda una fuente ya validada (y confirmada, si reemplaza a otra).
    @discardableResult
    func confirmImport(_ pending: SourceImport) throws -> SourceDefinition {
        let definition = try sourceStore.save(pending)
        customSources = sourceStore.list()
        rebuildRegistry()
        return definition
    }

    /// Quita una fuente importada. Lo que guardaste de ella (biblioteca, descargas) se conserva,
    /// pero no se podrá abrir hasta que la vuelvas a importar.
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

    // MARK: - Títulos

    /// Título del manga: en español si existe, si no en inglés, si no el principal de la fuente.
    func title(of manga: Manga) -> String {
        var shown = manga
        // Copias antiguas (p. ej. en Descargas) no traen títulos alternativos: se toman de la biblioteca.
        if shown.altTitles == nil,
           let saved = libraryEntries.first(where: { $0.manga.id == manga.id && $0.manga.sourceID == manga.sourceID }) {
            shown.altTitles = saved.manga.altTitles
        }
        return shown.displayTitle(.auto)
    }

    /// Completa, una sola vez por manga, los títulos en otros idiomas de lo que ya está
    /// en la biblioteca (se guardó antes de que existieran).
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

    // MARK: - Ajustes

    /// Aplica un cambio a los ajustes, lo guarda y reconstruye las fuentes si hace falta.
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

    // MARK: - Idioma de los capítulos

    /// Idioma que elegiste para este manga, si has elegido alguno.
    func chapterLanguage(for manga: Manga) -> String? {
        settings.mangaChapterLanguages[AppSettings.languageKey(sourceID: manga.sourceID, mangaID: manga.id)]
    }

    func setChapterLanguage(_ code: String, for manga: Manga) {
        updateSettings {
            $0.mangaChapterLanguages[AppSettings.languageKey(sourceID: manga.sourceID, mangaID: manga.id)] = code
        }
    }

    // MARK: - Navegación

    /// Va a la pestaña Buscar y abre el teclado en la barra de búsqueda.
    func openSearch() {
        focusSearch = true
        selectedTab = .browse
    }

    // MARK: - Biblioteca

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

    /// Solo guarda progreso de mangas que están en la biblioteca.
    func markRead(_ chapter: Chapter, in manga: Manga) async {
        await library.markRead(chapter, in: manga)
        await refreshLibrary()
    }

    // MARK: - Portadas

    /// Guarda la portada para verla sin conexión.
    func cacheCover(of manga: Manga) async {
        if await covers.cache(manga, headers: imageHeaders(for: manga)) != nil {
            coverVersion += 1
        }
    }

    /// Al abrir la app: baja las portadas que falten de biblioteca y descargas,
    /// y borra las de mangas que ya no están en ninguna de las dos.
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

    // MARK: - Descargas

    func refreshDownloads() async {
        let items = await downloads.all()
        downloadedIDs = Set(items.map(\.id))
    }

    func isDownloaded(_ chapter: Chapter) -> Bool {
        downloadedIDs.contains(chapter.id)
    }

    /// Capítulos descargados de un manga, en orden ascendente. Sirve para leer sin conexión.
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

    /// Cancela todo lo que está en cola o descargándose.
    func cancelAllDownloads() {
        for id in Array(downloading.keys) {
            cancelDownload(id)
        }
    }

    /// Borra varios capítulos descargados de una vez.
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

    /// Arranca trabajos de la cola mientras haya hueco.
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
                downloadError = "No se pudo descargar \(chapter.displayName): \(error.localizedDescription)"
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

    /// Envía el progreso global al sistema (barra en segundo plano).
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
