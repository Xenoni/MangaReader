#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore

/// Muestra una página del lector, venga de internet o de un archivo descargado.
struct PageImage: View {
    let url: URL
    /// Cabeceras que exige la fuente para servir la imagen (casi siempre vacío).
    var headers: [String: String] = [:]

    @State private var localImage: UIImage?
    @State private var localFailed = false

    var body: some View {
        if url.isFileURL {
            localContent
                .task(id: url) { await loadLocal() }
        } else {
            // Siempre con HeaderImage (aunque la fuente no pida cabeceras): reintenta si el servidor
            // limita las peticiones, en vez de dejar la página en error.
            HeaderImage(url: url, headers: headers) { phase in
                switch phase {
                case .loaded(let image):
                    Image(uiImage: image).resizable().scaledToFit()
                case .failed:
                    errorView
                case .loading:
                    loadingView
                }
            }
        }
    }

    @ViewBuilder
    private var localContent: some View {
        if let localImage {
            Image(uiImage: localImage)
                .resizable()
                .scaledToFit()
        } else if localFailed {
            errorView
        } else {
            loadingView
        }
    }

    private var errorView: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
            Text("No se pudo cargar la página")
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private var loadingView: some View {
        ProgressView()
            .tint(.white)
            .frame(maxWidth: .infinity, minHeight: 400)
    }

    private func loadLocal() async {
        localImage = nil
        localFailed = false
        let file = url
        let image = await Task.detached(priority: .userInitiated) {
            ImageDecoder.image(contentsOf: file, target: ImageLimits.page)
        }.value
        if let image {
            localImage = image
        } else {
            localFailed = true
        }
    }
}
#endif
