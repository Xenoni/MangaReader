#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore

/// Portada de un manga. Usa el archivo guardado en el iPhone si existe (funciona sin
/// conexión); si no, la carga de internet como antes.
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
                // Siempre con HeaderImage (aunque la fuente no pida cabeceras): reintenta si el servidor
                // limita las peticiones y recuerda las imágenes ya bajadas.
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
        // Se vuelve a comprobar cuando cambia el manga o se guarda una portada nueva.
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
