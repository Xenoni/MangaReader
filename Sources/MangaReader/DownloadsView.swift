#if canImport(SwiftUI)
import SwiftUI
import MangaCore

/// Downloads tab: active queue, saved chapters and space used.
struct DownloadsView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var background = BackgroundDownloads.shared

    @State private var items: [DownloadedChapter] = []
    @State private var totalBytes: Int64 = 0
    @State private var confirmDeleteAll = false
    /// Selection mode: long-press a chapter to start marking.
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var confirmDeleteSelected = false

    private var selectedItems: [DownloadedChapter] {
        items.filter { selection.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty && app.downloading.isEmpty {
                    ContentUnavailableView(
                        L("No downloads"),
                        systemImage: "arrow.down.circle",
                        description: Text(L("Swipe a chapter to the left and tap Download to read it offline."))
                    )
                } else {
                    list
                }
            }
            .navigationTitle(selecting ? L("%ld selected", selection.count) : L("Downloads"))
            .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
            .navigationDestination(for: Manga.self) { manga in
                MangaDetailView(manga: manga)
            }
            .toolbar {
                if !items.isEmpty && !selecting {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button {
                                selection = []
                                selecting = true
                            } label: {
                                Label(L("Select…"), systemImage: "checklist")
                            }
                            Button(role: .destructive) {
                                confirmDeleteAll = true
                            } label: {
                                Label(L("Delete all"), systemImage: "trash")
                            }
                        } label: {
                            Label(L("Options"), systemImage: "ellipsis.circle")
                        }
                    }
                }
                if selecting {
                    ToolbarItem(placement: .primaryAction) {
                        Button(L("Cancel")) { endSelecting() }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Menu {
                            Button(L("All")) { selection = Set(items.map(\.id)) }
                            Button(L("None")) { selection = [] }
                        } label: {
                            Label(L("Select"), systemImage: "checklist")
                        }
                        Spacer()
                        Button(L("Delete (%ld)", selection.count), role: .destructive) {
                            confirmDeleteSelected = true
                        }
                        .disabled(selection.isEmpty)
                    }
                }
            }
            .confirmationDialog(
                L("Delete all downloads?"),
                isPresented: $confirmDeleteAll,
                titleVisibility: .visible
            ) {
                Button(L("Delete all"), role: .destructive) {
                    Task { await app.deleteAllDownloads() }
                }
            }
            .confirmationDialog(
                L("Delete %ld downloaded chapters?", selection.count),
                isPresented: $confirmDeleteSelected,
                titleVisibility: .visible
            ) {
                Button(L("Delete %ld", selection.count), role: .destructive) {
                    let chosen = selectedItems
                    endSelecting()
                    Task { await app.deleteDownloads(chosen) }
                }
            }
            // Reloads whenever the set of downloaded chapters changes.
            .task(id: app.downloadedIDs) { await reload() }
        }
    }

    private func endSelecting() {
        selecting = false
        selection = []
    }

    private var list: some View {
        List(selection: $selection) {
            // While selecting, the active queue is hidden so the two don't mix.
            if !app.downloading.isEmpty && !selecting {
                Section {
                    ForEach(app.downloading.keys.sorted(), id: \.self) { id in
                        if let progress = app.downloading[id] {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(progress.label)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                ProgressView(value: progress.fraction)
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    app.cancelDownload(id)
                                } label: {
                                    Label(L("Cancel"), systemImage: "xmark")
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(L("In progress"))
                        Spacer()
                        Button(L("Cancel all"), role: .destructive) {
                            app.cancelAllDownloads()
                        }
                        .font(.caption)
                        .textCase(nil)
                    }
                } footer: {
                    Text(L("Background: %@", background.status))
                }
            }

            if !items.isEmpty {
                Section {
                    ForEach(items) { item in
                        row(for: item)
                    }
                } header: {
                    Text(L("Downloaded"))
                } footer: {
                    Text(L("Space used: %@", Self.sizeText(totalBytes)))
                }
            }
        }
        .environment(\.editMode, .constant(selecting ? .active : .inactive))
    }

    @ViewBuilder
    private func row(for item: DownloadedChapter) -> some View {
        let content = HStack(spacing: 12) {
            Color.gray.opacity(0.15)
                .frame(width: 36, height: 54)
                .overlay { CoverImage(manga: item.manga) }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(app.title(of: item.manga))
                    .font(.subheadline)
                    .lineLimit(1)
                Text(verbatim: "\(item.chapter.displayName) · \(Self.sizeText(item.sizeBytes))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        if selecting {
            // In selection mode a tap marks the row; it doesn't open the manga.
            content
        } else {
            NavigationLink(value: item.manga) {
                content
            }
            .swipeActions {
                Button(role: .destructive) {
                    Task { await app.deleteDownload(item) }
                } label: {
                    Label(L("Delete"), systemImage: "trash")
                }
            }
            // Long-press: start selecting with this chapter marked.
            .contextMenu {
                Button {
                    selection = [item.id]
                    selecting = true
                } label: {
                    Label(L("Select"), systemImage: "checkmark.circle")
                }
                Button(role: .destructive) {
                    Task { await app.deleteDownload(item) }
                } label: {
                    Label(L("Delete"), systemImage: "trash")
                }
            }
        }
    }

    private func reload() async {
        items = await app.downloads.all()
        totalBytes = await app.downloads.totalSizeBytes()
    }

    private static func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
#endif
