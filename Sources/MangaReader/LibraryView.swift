#if canImport(SwiftUI)
import SwiftUI
import MangaCore

struct LibraryView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        NavigationStack {
            Group {
                if app.libraryEntries.isEmpty {
                    ContentUnavailableView(
                        "Tu biblioteca está vacía",
                        systemImage: "books.vertical",
                        description: Text("Pulsa la lupa para buscar un manga y toca el corazón para guardarlo.")
                    )
                } else {
                    ScrollView {
                        MangaGrid(mangas: app.libraryEntries.map(\.manga))
                            .padding(.top, 8)
                    }
                }
            }
            .navigationTitle("Biblioteca")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        app.openSearch()
                    } label: {
                        Label("Buscar", systemImage: "magnifyingglass")
                    }
                }
            }
            .navigationDestination(for: Manga.self) { manga in
                MangaDetailView(manga: manga)
            }
        }
    }
}
#endif
