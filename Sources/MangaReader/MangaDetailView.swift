#if canImport(SwiftUI)
import SwiftUI
import MangaCore

struct MangaDetailView: View {
    @EnvironmentObject private var app: AppModel
    let manga: Manga

    @State private var chapters: [Chapter] = []
    /// Languages the source has this manga in (empty if the source doesn't distinguish languages).
    @State private var languages: [String] = []
    /// Chapter language currently shown.
    @State private var language: String?
    @State private var isLoading = true
    @State private var errorMessage: String?
    /// true when there's no network and only downloaded chapters are shown.
    @State private var offlineOnly = false
    @State private var newestFirst = true
    @State private var reading: Chapter?
    /// Selection mode: mark several chapters and download them at once.
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var confirmDownloadAll = false

    /// Chapters already saved or queued: they aren't requested again.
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
                Text(L("Chapters (%ld)", chapters.count))
            } footer: {
                if offlineOnly {
                    Text(L("Offline: only downloaded chapters are shown."))
                }
            }
        }
        .navigationTitle(app.title(of: manga))
        .environment(\.editMode, .constant(selecting ? .active : .inactive))
        .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
        .toolbar { toolbarContent }
        .confirmationDialog(
            L("Download %ld chapters?", allPending.count),
            isPresented: $confirmDownloadAll,
            titleVisibility: .visible
        ) {
            Button(L("Download %ld", allPending.count)) {
                app.enqueueDownloads(allPending, of: manga)
            }
        } message: {
            Text(L("They take up space on the iPhone and download two at a time."))
        }
        .task { await load() }
        .fullScreenCover(item: $reading) { chapter in
            ReaderView(manga: manga, chapters: chapters, start: chapter)
                .environmentObject(app)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .primaryAction) {
                Button(L("Cancel")) { endSelecting() }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Menu {
                    Button(L("All pending")) {
                        selection = Set(allPending.map(\.id))
                    }
                    Button(L("Unread only")) {
                        let unread = DownloadPlanner.pending(
                            in: chapters,
                            excluding: unavailableIDs,
                            readIDs: app.readChapterIDs(for: manga),
                            unreadOnly: true
                        )
                        selection = Set(unread.map(\.id))
                    }
                    Button(L("None")) { selection = [] }
                } label: {
                    Label(L("Select"), systemImage: "checklist")
                }
                Spacer()
                Button(L("Download (%ld)", selectedToDownload.count)) {
                    app.enqueueDownloads(selectedToDownload, of: manga)
                    endSelecting()
                }
                .disabled(selectedToDownload.isEmpty)
            }
        }
        // Two `if`s in a row (instead of if/else): the toolbar builder
        // accepts `if` but not always `else`.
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
                        newestFirst ? L("Oldest first") : L("Newest first"),
                        systemImage: "arrow.up.arrow.down"
                    )
                }
            }
            // Its own button (next to the heart) instead of hidden behind the three dots.
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        selection = []
                        selecting = true
                    } label: {
                        Label(L("Choose chapters…"), systemImage: "checklist")
                    }
                    Button {
                        confirmDownloadAll = true
                    } label: {
                        Label(L("Download all pending"), systemImage: "arrow.down.circle")
                    }
                    Divider()
                    Button(L("Download the next %ld unread", 5)) { downloadUnread(5) }
                    Button(L("Download the next %ld unread", 10)) { downloadUnread(10) }
                    Button(L("Download the next %ld unread", 25)) { downloadUnread(25) }
                } label: {
                    Label(L("Download"), systemImage: "arrow.down.circle")
                }
                .disabled(offlineOnly || chapters.isEmpty)
            }
        }
    }

    private func endSelecting() {
        selecting = false
        selection = []
    }

    // MARK: - Chapters

    /// Chapter language: chosen here, per manga, among the ones the source has.
    @ViewBuilder
    private var languageRow: some View {
        if languages.count > 1 {
            Picker(L("Language"), selection: Binding(
                get: { language ?? languages[0] },
                set: { changeLanguage($0) }
            )) {
                ForEach(languages, id: \.self) { code in
                    Text(ChapterLanguage.name(for: code)).tag(code)
                }
            }
            .disabled(selecting)
        } else if let only = languages.first {
            LabeledContent(L("Language"), value: ChapterLanguage.name(for: only))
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
                Button(L("Retry")) { Task { await load() } }
            }
        } else if chapters.isEmpty {
            Text(L("No chapters available."))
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
            // In selection mode a tap marks the row; it doesn't open the reader.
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
                        Label(L("From here"), systemImage: "arrow.down.to.line")
                    }
                    .tint(.indigo)
                }
            }
        }
    }

    /// Status icon: a progress ring while downloading, an arrow once saved.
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

    /// Swipe action on a chapter: download, cancel or delete depending on its state.
    @ViewBuilder
    private func downloadAction(for chapter: Chapter) -> some View {
        if app.downloading[chapter.id] != nil {
            Button {
                app.cancelDownload(chapter.id)
            } label: {
                Label(L("Cancel"), systemImage: "xmark.circle")
            }
            .tint(.orange)
        } else if app.isDownloaded(chapter) {
            Button(role: .destructive) {
                Task { await app.deleteDownload(chapter, of: manga) }
            } label: {
                Label(L("Delete"), systemImage: "trash")
            }
        } else {
            Button {
                app.enqueueDownload(chapter, of: manga)
            } label: {
                Label(L("Download"), systemImage: "arrow.down.circle")
            }
            .tint(.blue)
        }
    }

    /// Queues the next chapters you haven't read or downloaded, in reading order.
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

    // MARK: - Header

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

    // MARK: - Data

    /// Fetches the manga's languages and then the chapters in the chosen language.
    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let available = try await app.source(for: manga).availableLanguages(for: manga)
            languages = available
            language = initialLanguage(among: available)
        } catch {
            // No language list: try the chapters anyway (and their offline fallback).
            languages = []
            language = nil
        }
        await loadChapters()
    }

    /// The one you chose for this manga; otherwise the iPhone's, then English, then the first.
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
            // If you picked another language meanwhile, this response is stale.
            guard requested == language else { return }
            chapters = loaded
            offlineOnly = false
        } catch {
            if !(error is CancellationError), requested == language {
                // No network: downloaded chapters can still be read.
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
