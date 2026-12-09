#if canImport(SwiftUI)
import SwiftUI
import MangaCore

/// Grid of covers. Each cell navigates to `MangaDetailView`
/// (the destination is declared with `.navigationDestination(for: Manga.self)`).
struct MangaGrid: View {
    let mangas: [Manga]

    /// `alignment: .top`: without it, SwiftUI centres each cell in its row, and a cover with a
    /// one-line title sits lower than those with two-line titles.
    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 12, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(mangas) { manga in
                NavigationLink(value: manga) {
                    MangaCell(manga: manga)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }
}

struct MangaCell: View {
    @EnvironmentObject private var app: AppModel
    let manga: Manga

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.gray.opacity(0.15)
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay {
                    CoverImage(manga: manga)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(app.title(of: manga))
                .font(.caption)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
#endif
