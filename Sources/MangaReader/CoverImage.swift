#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore

/// A manga's cover. Uses the file saved on the iPhone if there is one (works offline);
/// otherwise loads it from the internet.
struct CoverImage: View {
    @EnvironmentObject private var app: AppModel
    let manga: Manga

    @State private var localImage: UIImage?

    var body: some View {
        Group {
            if let localImage {
                Image(uiImage: localImage)
                    .resizable()
                    .scaledToFill()
            } else {
                // Always through HeaderImage (even if the source needs no headers): it retries when the server
                // rate-limits, and remembers images already downloaded.
                HeaderImage(url: manga.coverURL, headers: app.imageHeaders(for: manga), target: ImageLimits.cover) { phase in
                    switch phase {
                    case .loaded(let image):
                        Image(uiImage: image).resizable().scaledToFill()
                    case .failed:
                        Image(systemName: "photo").foregroundStyle(.secondary)
                    case .loading:
                        ProgressView()
                    }
                }
            }
        }
        // Checked again when the manga changes or a new cover is saved.
        .task(id: "\(manga.sourceID)/\(manga.id)/\(app.coverVersion)") {
            await loadLocal()
        }
    }

    private func loadLocal() async {
        guard let url = app.covers.localURL(for: manga) else {
            localImage = nil
            return
        }
        let image = await Task.detached(priority: .userInitiated) {
            ImageDecoder.image(contentsOf: url, target: ImageLimits.cover)
        }.value
        localImage = image
    }
}
#endif
