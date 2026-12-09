#if canImport(SwiftUI)
import SwiftUI
import MangaCore

@MainActor
final class BrowseViewModel: ObservableObject {
    @Published private(set) var mangas: [Manga] = []
    @Published private(set) var isLoading = false
    @Published private(set) var canLoadMore = true
    @Published private(set) var errorMessage: String?

    private var page = 1
    private var currentQuery = ""
    /// Sube cada vez que empieza una búsqueda nueva, para descartar respuestas viejas.
    private var generation = 0

    /// Vacía la lista (no hay ninguna fuente activa).
    func clear() {
        generation += 1
        mangas = []
        isLoading = false
        canLoadMore = false
        errorMessage = nil
    }

    func reload(query: String, source: any Source) async {
        generation += 1
        currentQuery = query
        page = 1
        canLoadMore = true
        isLoading = false
        errorMessage = nil
        mangas = []
        await loadMore(source: source)
    }

    func loadMore(source: any Source) async {
        guard !isLoading, canLoadMore else { return }
        let ticket = generation
        let query = currentQuery
        let requestedPage = page
        isLoading = true

        do {
            let result: [Manga]
            if query.isEmpty {
                result = try await source.popular(page: requestedPage)
            } else {
                result = try await source.search(query: query, page: requestedPage)
            }
            guard ticket == generation else { return }

            var known = Set(mangas.map(\.id))
            let fresh = result.filter { known.insert($0.id).inserted }   // sin repetidos, tampoco dentro de la página
            mangas += fresh
            // Si la página no trae nada nuevo (lista vacía o repetida, como las webs que muestran todo
            // en una sola página), no hay más que cargar.
            canLoadMore = !fresh.isEmpty
            page = requestedPage + 1
            errorMessage = nil
        } catch {
            guard ticket == generation else { return }
            // Si se canceló (por ejemplo, al abrir un manga), no es un error; pero hay que soltar
            // `isLoading`, o la lista se quedaría cargando para siempre.
            let cancelled = error is CancellationError || (error as? URLError)?.code == .cancelled
            if !cancelled { errorMessage = error.localizedDescription }
        }
        isLoading = false
    }

    func retry(source: any Source) async {
        errorMessage = nil
        await loadMore(source: source)
    }
}

/// Todo lo que, al cambiar, obliga a volver a pedir la lista.
private struct SearchKey: Hashable {
    var query: String
    var sourceID: String
    var registryVersion: Int
}

struct BrowseView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var viewModel = BrowseViewModel()
    @State private var query = ""
    /// true = la barra de búsqueda está activa (teclado abierto).
    @State private var searchPresented = false

    var body: some View {
        NavigationStack {
            ScrollView {
                MangaGrid(mangas: viewModel.mangas)
                    .padding(.top, 8)

                footer
            }
            .navigationTitle("Buscar")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    sourceMenu
                }
            }
            .searchable(
                text: $query,
                isPresented: $searchPresented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Buscar manga"
            )
            // Si llegas desde la lupa de Biblioteca, abre el teclado al aparecer.
            .task(id: app.focusSearch) {
                guard app.focusSearch else { return }
                try? await Task.sleep(for: .milliseconds(350))
                searchPresented = true
                app.focusSearch = false
            }
            .navigationDestination(for: Manga.self) { manga in
                MangaDetailView(manga: manga)
            }
            // Se relanza cada vez que cambia el texto; la pausa evita una petición por tecla.
            .task(id: SearchKey(
                query: query,
                sourceID: app.source?.id ?? "",
                registryVersion: app.registryVersion
            )) {
                let text = query.trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    try? await Task.sleep(for: .milliseconds(400))
                }
                guard !Task.isCancelled else { return }
                guard let source = app.source else {
                    viewModel.clear()
                    return
                }
                await viewModel.reload(query: text, source: source)
            }
        }
    }

    /// Selector de fuente: muestra la actual y deja cambiarla.
    private var sourceMenu: some View {
        Menu {
            Picker("Fuente", selection: Binding(
                get: { app.source?.id ?? "" },
                set: { id in app.updateSettings { $0.selectedSourceID = id } }
            )) {
                ForEach(app.enabledSources, id: \.id) { source in
                    Text(source.name).tag(source.id)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(app.source?.name ?? "Sin fuentes")
                Image(systemName: "chevron.down").font(.caption2)
            }
        }
        .disabled(app.source == nil)
    }

    @ViewBuilder
    private var footer: some View {
        if app.source == nil {
            Text("No hay fuentes activas. Actívalas en Ajustes.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
        } else if viewModel.isLoading {
            ProgressView().padding()
        } else if let message = viewModel.errorMessage {
            VStack(spacing: 8) {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Reintentar") {
                    if let source = app.source {
                        Task { await viewModel.retry(source: source) }
                    }
                }
            }
            .padding()
        } else if viewModel.canLoadMore, !viewModel.mangas.isEmpty {
            // Al llegar al final de la lista se pide la página siguiente.
            Color.clear
                .frame(height: 1)
                .onAppear {
                    if let source = app.source {
                        Task { await viewModel.loadMore(source: source) }
                    }
                }
        } else if viewModel.mangas.isEmpty {
            Text("Sin resultados")
                .foregroundStyle(.secondary)
                .padding()
        }
    }
}
#endif
