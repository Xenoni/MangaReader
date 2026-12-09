#if canImport(SwiftUI)
import SwiftUI
import MangaCore

/// Pestaña Descargas: cola en curso, capítulos guardados y espacio usado.
struct DownloadsView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var background = BackgroundDownloads.shared

    @State private var items: [DownloadedChapter] = []
    @State private var totalBytes: Int64 = 0
    @State private var confirmDeleteAll = false
    /// Modo selección: se mantiene pulsado un capítulo para empezar a marcar.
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
                        "Sin descargas",
                        systemImage: "arrow.down.circle",
                        description: Text("Desliza un capítulo hacia la izquierda y pulsa Descargar para leerlo sin conexión.")
                    )
                } else {
                    list
                }
            }
            .navigationTitle(selecting ? "\(selection.count) seleccionados" : "Descargas")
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
                                Label("Seleccionar…", systemImage: "checklist")
                            }
                            Button(role: .destructive) {
                                confirmDeleteAll = true
                            } label: {
                                Label("Borrar todo", systemImage: "trash")
                            }
                        } label: {
                            Label("Opciones", systemImage: "ellipsis.circle")
                        }
                    }
                }
                if selecting {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Cancelar") { endSelecting() }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Menu {
                            Button("Todos") { selection = Set(items.map(\.id)) }
                            Button("Ninguno") { selection = [] }
                        } label: {
                            Label("Seleccionar", systemImage: "checklist")
                        }
                        Spacer()
                        Button("Borrar (\(selection.count))", role: .destructive) {
                            confirmDeleteSelected = true
                        }
                        .disabled(selection.isEmpty)
                    }
                }
            }
            .confirmationDialog(
                "¿Borrar todas las descargas?",
                isPresented: $confirmDeleteAll,
                titleVisibility: .visible
            ) {
                Button("Borrar todo", role: .destructive) {
                    Task { await app.deleteAllDownloads() }
                }
            }
            .confirmationDialog(
                "¿Borrar \(selection.count) capítulos descargados?",
                isPresented: $confirmDeleteSelected,
                titleVisibility: .visible
            ) {
                Button("Borrar \(selection.count)", role: .destructive) {
                    let chosen = selectedItems
                    endSelecting()
                    Task { await app.deleteDownloads(chosen) }
                }
            }
            // Se recarga cada vez que cambia el conjunto de capítulos descargados.
            .task(id: app.downloadedIDs) { await reload() }
        }
    }

    private func endSelecting() {
        selecting = false
        selection = []
    }

    private var list: some View {
        List(selection: $selection) {
            // Mientras se selecciona, la cola en curso se oculta para no mezclarla.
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
                                    Label("Cancelar", systemImage: "xmark")
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("En curso")
                        Spacer()
                        Button("Cancelar todo", role: .destructive) {
                            app.cancelAllDownloads()
                        }
                        .font(.caption)
                        .textCase(nil)
                    }
                } footer: {
                    Text("Segundo plano: \(background.status)")
                }
            }

            if !items.isEmpty {
                Section {
                    ForEach(items) { item in
                        row(for: item)
                    }
                } header: {
                    Text("Descargados")
                } footer: {
                    Text("Espacio usado: \(Self.sizeText(totalBytes))")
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
                Text("\(item.chapter.displayName) · \(Self.sizeText(item.sizeBytes))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        if selecting {
            // En modo selección el toque marca la fila, no abre el manga.
            content
        } else {
            NavigationLink(value: item.manga) {
                content
            }
            .swipeActions {
                Button(role: .destructive) {
                    Task { await app.deleteDownload(item) }
                } label: {
                    Label("Borrar", systemImage: "trash")
                }
            }
            // Mantener pulsado: empezar a seleccionar con este capítulo marcado.
            .contextMenu {
                Button {
                    selection = [item.id]
                    selecting = true
                } label: {
                    Label("Seleccionar", systemImage: "checkmark.circle")
                }
                Button(role: .destructive) {
                    Task { await app.deleteDownload(item) }
                } label: {
                    Label("Borrar", systemImage: "trash")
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
