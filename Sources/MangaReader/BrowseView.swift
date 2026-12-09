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
    /// Goes up each time a new search starts, to discard stale responses.
    private var generation = 0

    /// Empties the list (no source is turned on).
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
            let fresh = result.filter { known.insert($0.id).inserted }   // no repeats, not even within the page
            mangas += fresh
            // If the page brings nothing new (an empty or repeated list, like sites that show everything
            // on one page), there is nothing more to load.
            canLoadMore = !fresh.isEmpty
            page = requestedPage + 1
            errorMessage = nil
        } catch {
            guard ticket == generation else { return }
            // If it was cancelled (for example, by opening a manga), it isn't an error; but `isLoading`
            // must be released, or the list would stay loading forever.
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

/// Everything that, when it changes, requires fetching the list again.
private struct SearchKey: Hashable {
    var query: String
    var sourceID: String
    var registryVersion: Int
}

struct BrowseView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var viewModel = BrowseViewModel()
    @State private var query = ""
    /// true = the search bar is active (keyboard open).
    @State private var searchPresented = false

    var body: some View {
        NavigationStack {
            ScrollView {
                MangaGrid(mangas: viewModel.mangas)
                    .padding(.top, 8)

                footer
            }
            .navigationTitle(L("Browse"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    sourceMenu
                }
            }
            .searchable(
                text: $query,
                isPresented: $searchPresented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: L("Search manga")
            )
            // Coming from the Library's magnifying glass, open the keyboard on appear.
            .task(id: app.focusSearch) {
                guard app.focusSearch else { return }
                try? await Task.sleep(for: .milliseconds(350))
                searchPresented = true
                app.focusSearch = false
            }
            .navigationDestination(for: Manga.self) { manga in
                MangaDetailView(manga: manga)
            }
            // Restarts every time the text changes; the pause avoids one request per keystroke.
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

    /// Source picker: shows the current one and lets you change it.
    private var sourceMenu: some View {
        Menu {
            Picker(L("Source"), selection: Binding(
                get: { app.source?.id ?? "" },
                set: { id in app.updateSettings { $0.selectedSourceID = id } }
            )) {
                ForEach(app.enabledSources, id: \.id) { source in
                    Text(source.name).tag(source.id)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(app.source?.name ?? L("No sources"))
                Image(systemName: "chevron.down").font(.caption2)
            }
        }
        .disabled(app.source == nil)
    }

    @ViewBuilder
    private var footer: some View {
        if app.source == nil {
            Text(L("No sources are turned on. Turn them on in Settings."))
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
                Button(L("Retry")) {
                    if let source = app.source {
                        Task { await viewModel.retry(source: source) }
                    }
                }
            }
            .padding()
        } else if viewModel.canLoadMore, !viewModel.mangas.isEmpty {
            // Reaching the end of the list requests the next page.
            Color.clear
                .frame(height: 1)
                .onAppear {
                    if let source = app.source {
                        Task { await viewModel.loadMore(source: source) }
                    }
                }
        } else if viewModel.mangas.isEmpty {
            Text(L("No results"))
                .foregroundStyle(.secondary)
                .padding()
        }
    }
}
#endif
