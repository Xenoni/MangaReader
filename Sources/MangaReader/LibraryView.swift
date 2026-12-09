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
                        L("Your library is empty"),
                        systemImage: "books.vertical",
                        description: Text(L("Tap the magnifying glass to find a manga, and the heart to save it."))
                    )
                } else {
                    ScrollView {
                        MangaGrid(mangas: app.libraryEntries.map(\.manga))
                            .padding(.top, 8)
                    }
                }
            }
            .navigationTitle(L("Library"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        app.openSearch()
                    } label: {
                        Label(L("Browse"), systemImage: "magnifyingglass")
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
