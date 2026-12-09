#if canImport(SwiftUI)
import SwiftUI
import MangaCore

struct MangaDetailView: View {
    @EnvironmentObject private var app: AppModel
    let manga: Manga

    @State private var chapters: [Chapter] = []
    /// Idiomas en los que la fuente tiene este manga (vacío si no distingue idiomas).
    @State private var languages: [String] = []
    /// Idioma de capítulos que se está mostrando.
    @State private var language: String?
    @State private var isLoading = true
    @State private var errorMessage: String?
    /// true cuando no hay red y solo se muestran los capítulos descargados.
    @State private var offlineOnly = false
    @State private var newestFirst = true
    @State private var reading: Chapter?
    /// Modo selección: marcas varios capítulos y los descargas de una vez.
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var confirmDownloadAll = false

    /// Capítulos que ya están guardados o en cola: no se vuelven a pedir.
    private var unavailableIDs: Set<String> {
        app.downloadedIDs.union(app.downloading.keys)
    }

    private var selectedToDownload: [Chapter] {
        DownloadPlanner.selected(selection, in: chapters, excluding: unavailableIDs)
    }

    private var allPending: [Chapter] {
        DownloadPlanner.pending(in: chapters, excluding: unavailableIDs)
    }

    private var displayedChapters: [Chapter] {
        newestFirst ? Array(chapters.reversed()) : chapters
    }

    var body: some View {
        List(selection: $selection) {
            Section {
                header
            }

            Section {
                languageRow
                chapterRows
            } header: {
                Text("Capítulos (\(chapters.count))")
            } footer: {
                if offlineOnly {
                    Text("Sin conexión: solo se muestran los capítulos descargados.")
                }
            }
        }
        .navigationTitle(app.title(of: manga))
        .environment(\.editMode, .constant(selecting ? .active : .inactive))
        .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
        .toolbar { toolbarContent }
        .confirmationDialog(
            "¿Descargar \(allPending.count) capítulos?",
            isPresented: $confirmDownloadAll,
            titleVisibility: .visible
        ) {
            Button("Descargar \(allPending.count)") {
                app.enqueueDownloads(allPending, of: manga)
            }
        } message: {
            Text("Ocupan espacio en el iPhone y se bajan de dos en dos.")
        }
        .task { await load() }
        .fullScreenCover(item: $reading) { chapter in
            ReaderView(manga: manga, chapters: chapters, start: chapter)
                .environmentObject(app)
        }
    }

    // MARK: - Barra de herramientas

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .primaryAction) {
                Button("Cancelar") { endSelecting() }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Menu {
                    Button("Todos los pendientes") {
                        selection = Set(allPending.map(\.id))
                    }
                    Button("Solo sin leer") {
                        let unread = DownloadPlanner.pending(
                            in: chapters,
                            excluding: unavailableIDs,
                            readIDs: app.readChapterIDs(for: manga),
                            unreadOnly: true
                        )
                        selection = Set(unread.map(\.id))
                    }
                    Button("Ninguno") { selection = [] }
                } label: {
                    Label("Seleccionar", systemImage: "checklist")
                }
                Spacer()
                Button("Descargar (\(selectedToDownload.count))") {
                    app.enqueueDownloads(selectedToDownload, of: manga)
                    endSelecting()
                }
                .disabled(selectedToDownload.isEmpty)
            }
        }
        // Dos `if` seguidos (en vez de if/else): el generador de barras de herramientas
        // admite `if` pero no siempre `else`.
        if !selecting {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await app.toggleLibrary(manga) }
                } label: {
                    Image(systemName: app.isInLibrary(manga) ? "heart.fill" : "heart")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    newestFirst.toggle()
                } label: {
                    Label(
                        newestFirst ? "Más antiguos primero" : "Más nuevos primero",
                        systemImage: "arrow.up.arrow.down"
                    )
                }
            }
            // Botón propio (junto al corazón) en vez de ir escondido en los tres puntos.
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        selection = []
                        selecting = true
                    } label: {
                        Label("Elegir capítulos…", systemImage: "checklist")
                    }
                    Button {
                        confirmDownloadAll = true
                    } label: {
                        Label("Descargar todos los pendientes", systemImage: "arrow.down.circle")
                    }
                    Divider()
                    Button("Descargar los próximos 5 sin leer") { downloadUnread(5) }
                    Button("Descargar los próximos 10 sin leer") { downloadUnread(10) }
                    Button("Descargar los próximos 25 sin leer") { downloadUnread(25) }
                } label: {
                    Label("Descargar", systemImage: "arrow.down.circle")
                }
                .disabled(offlineOnly || chapters.isEmpty)
            }
        }
    }

    private func endSelecting() {
        selecting = false
        selection = []
    }

    // MARK: - Capítulos

    /// Idioma de los capítulos: se elige aquí, en cada manga, entre los que tiene la fuente.
    @ViewBuilder
    private var languageRow: some View {
        if languages.count > 1 {
            Picker("Idioma", selection: Binding(
                get: { language ?? languages[0] },
                set: { changeLanguage($0) }
            )) {
                ForEach(languages, id: \.self) { code in
                    Text(ChapterLanguage.name(for: code)).tag(code)
                }
            }
            .disabled(selecting)
        } else if let only = languages.first {
            LabeledContent("Idioma", value: ChapterLanguage.name(for: only))
        }
    }

    @ViewBuilder
    private var chapterRows: some View {
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity)
        } else if let errorMessage {
            VStack(alignment: .leading, spacing: 8) {
                Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
                Button("Reintentar") { Task { await load() } }
            }
        } else if chapters.isEmpty {
            Text("No hay capítulos disponibles.")
                .foregroundStyle(.secondary)
        } else {
            let readIDs = app.readChapterIDs(for: manga)
            ForEach(displayedChapters) { chapter in
                chapterRow(chapter, isRead: readIDs.contains(chapter.id))
            }
        }
    }

    @ViewBuilder
    private func chapterRow(_ chapter: Chapter, isRead: Bool) -> some View {
        let content = HStack {
            Text(chapter.displayName)
                .foregroundStyle(isRead ? .secondary : .primary)
            Spacer()
            downloadIndicator(for: chapter)
            if isRead {
                Image(systemName: "checkmark")
                    .foregroundStyle(.secondary)
            }
        }
        if selecting {
            // En modo selección el toque marca la fila, no abre el lector.
            content
        } else {
            Button {
                reading = chapter
            } label: {
                content
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                downloadAction(for: chapter)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                if !unavailableIDs.contains(chapter.id), !offlineOnly {
                    Button {
                        let batch = DownloadPlanner.fromChapter(
                            chapter.id,
                            in: chapters,
                            excluding: unavailableIDs
                        )
                        app.enqueueDownloads(batch, of: manga)
                    } label: {
                        Label("Desde aquí", systemImage: "arrow.down.to.line")
                    }
                    .tint(.indigo)
                }
            }
        }
    }

    /// Icono de estado: anillo de progreso mientras baja, flecha cuando ya está guardado.
    @ViewBuilder
    private func downloadIndicator(for chapter: Chapter) -> some View {
        if let progress = app.downloading[chapter.id] {
            ProgressView(value: progress.fraction)
                .progressViewStyle(.circular)
                .frame(width: 20, height: 20)
        } else if app.isDownloaded(chapter) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.secondary)
        }
    }

    /// Acción al deslizar el capítulo: descargar, cancelar o borrar según su estado.
    @ViewBuilder
    private func downloadAction(for chapter: Chapter) -> some View {
        if app.downloading[chapter.id] != nil {
            Button {
                app.cancelDownload(chapter.id)
            } label: {
                Label("Cancelar", systemImage: "xmark.circle")
            }
            .tint(.orange)
        } else if app.isDownloaded(chapter) {
            Button(role: .destructive) {
                Task { await app.deleteDownload(chapter, of: manga) }
            } label: {
                Label("Borrar", systemImage: "trash")
            }
        } else {
            Button {
                app.enqueueDownload(chapter, of: manga)
            } label: {
                Label("Descargar", systemImage: "arrow.down.circle")
            }
            .tint(.blue)
        }
    }

    /// Encola los próximos capítulos que no has leído ni descargado, en orden de lectura.
    private func downloadUnread(_ count: Int) {
        let pending = DownloadPlanner.pending(
            in: chapters,
            excluding: unavailableIDs,
            readIDs: app.readChapterIDs(for: manga),
            unreadOnly: true,
            limit: count
        )
        app.enqueueDownloads(pending, of: manga)
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Color.gray.opacity(0.15)
                .frame(width: 100, height: 150)
                .overlay {
                    CoverImage(manga: manga)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 6) {
                Text(app.title(of: manga)).font(.headline)
                if let status = manga.status {
                    Text(status.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let summary = manga.summary {
                    Text(summary)
                        .font(.footnote)
                        .lineLimit(6)
                }
            }
        }
    }

    // MARK: - Datos

    /// Pide los idiomas del manga y luego los capítulos del idioma elegido.
    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let available = try await app.source(for: manga).availableLanguages(for: manga)
            languages = available
            language = initialLanguage(among: available)
        } catch {
            // Sin lista de idiomas: se intenta igual con los capítulos (y su plan B sin conexión).
            languages = []
            language = nil
        }
        await loadChapters()
    }

    /// El que elegiste para este manga; si no has elegido, el del iPhone, luego inglés, luego el primero.
    private func initialLanguage(among available: [String]) -> String? {
        if let saved = app.chapterLanguage(for: manga), available.contains(saved) {
            return saved
        }
        return ChapterLanguage.defaultChoice(available: available, preferred: ChapterLanguage.preferredCodes())
    }

    private func changeLanguage(_ code: String) {
        guard code != language else { return }
        language = code
        selection = []
        app.setChapterLanguage(code, for: manga)
        Task { await loadChapters() }
    }

    private func loadChapters() async {
        isLoading = true
        errorMessage = nil
        let requested = language
        do {
            let loaded = try await app.source(for: manga).chapters(for: manga, language: requested)
            // Si mientras tanto elegiste otro idioma, esta respuesta ya no vale.
            guard requested == language else { return }
            chapters = loaded
            offlineOnly = false
        } catch {
            if !(error is CancellationError), requested == language {
                // Sin red: si hay capítulos descargados, se pueden leer igualmente.
                let local = await app.downloadedChapters(for: manga)
                if local.isEmpty {
                    errorMessage = error.localizedDescription
                } else {
                    chapters = local
                    offlineOnly = true
                }
            }
        }
        isLoading = false
    }
}
#endif
