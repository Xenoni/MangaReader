#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore

/// Estado de una imagen que se está pidiendo a internet.
enum HeaderImagePhase {
    case loading
    case loaded(UIImage)
    case failed
}

/// Imágenes ya bajadas, para no repetir la petición al volver a verlas.
enum HeaderImageCache {
    static let shared: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 120 * 1024 * 1024
        return cache
    }()
}

/// Imagen de internet que se pide con cabeceras propias (por ejemplo `Referer`), cosa que
/// `AsyncImage` no permite. Se usa para todas las fuentes (con o sin cabeceras): reintenta si el servidor
/// limita las peticiones y recuerda en memoria lo ya bajado.
struct HeaderImage<Content: View>: View {
    let url: URL?
    let headers: [String: String]
    /// Tamaño máximo al decodificar (página o portada).
    let target: ImageLimits.Target
    let content: (HeaderImagePhase) -> Content

    @State private var phase: HeaderImagePhase

    init(
        url: URL?,
        headers: [String: String],
        target: ImageLimits.Target = ImageLimits.page,
        @ViewBuilder content: @escaping (HeaderImagePhase) -> Content
    ) {
        self.url = url
        self.headers = headers
        self.target = target
        self.content = content
        // Si la imagen ya está en memoria se ve desde el primer cuadro, sin parpadeo de «cargando».
        if let url, let cached = HeaderImageCache.shared.object(forKey: url as NSURL) {
            _phase = State(initialValue: .loaded(cached))
        } else {
            _phase = State(initialValue: .loading)
        }
    }

    var body: some View {
        content(phase)
            .task(id: url) { await load() }
    }

    /// Cuánto esperar antes de reintentar: si el servidor limita las peticiones (429) se respeta su
    /// `Retry-After` (entre 1 y 8 s) o se espera 1,5 s más en cada intento; con otros fallos, algo menos.
    private static func delay(after response: HTTPURLResponse, attempt: Int) -> UInt64 {
        var seconds = 0.7 * Double(attempt + 1)
        if response.statusCode == 429 {
            if let header = response.value(forHTTPHeaderField: "Retry-After"), let asked = Double(header) {
                seconds = min(max(asked, 1), 8)
            } else {
                seconds = 1.5 * Double(attempt + 1)
            }
        }
        return UInt64(seconds * 1_000_000_000)
    }

    private func load() async {
        guard let url else {
            phase = .failed
            return
        }
        if let cached = HeaderImageCache.shared.object(forKey: url as NSURL) {
            phase = .loaded(cached)
            return
        }
        phase = .loading

        var request = URLRequest(url: url)
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }

        // Hasta 4 intentos: si el servidor limita las peticiones o la red falla un momento, la portada
        // no se queda en blanco hasta que la vista se vuelva a crear.
        let attempts = 4
        for attempt in 0..<attempts {
            let isLast = attempt == attempts - 1
            do {
                let (data, response) = try await URLSession.cookieless.data(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    let temporary = http.statusCode == 429 || http.statusCode >= 500
                    if temporary, !isLast {
                        try await Task.sleep(nanoseconds: Self.delay(after: http, attempt: attempt))
                        continue
                    }
                    phase = .failed
                    return
                }
                // Se decodifica fuera del hilo principal para que el desplazamiento no se trabe, y con
                // límite de píxeles: una imagen con dimensiones absurdas se rechaza en vez de cerrar la app.
                let target = self.target
                let image = await Task.detached(priority: .userInitiated) {
                    ImageDecoder.image(data: data, target: target)
                }.value
                guard let image else {
                    phase = .failed
                    return
                }
                HeaderImageCache.shared.setObject(image, forKey: url as NSURL, cost: ImageDecoder.cost(of: image))
                phase = .loaded(image)
                return
            } catch {
                // Si se canceló porque la vista desapareció, no se marca como error ni se reintenta.
                if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
                if isLast {
                    phase = .failed
                    return
                }
                do {
                    try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 700_000_000)
                } catch {
                    return
                }
            }
        }
    }
}
#endif
