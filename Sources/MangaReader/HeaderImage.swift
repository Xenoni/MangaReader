#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore

/// State of an image being fetched from the internet.
enum HeaderImagePhase {
    case loading
    case loaded(UIImage)
    case failed
}

/// Images already downloaded, so coming back to them doesn't repeat the request.
enum HeaderImageCache {
    static let shared: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 120 * 1024 * 1024
        return cache
    }()
}

/// An internet image requested with custom headers (for example `Referer`), which `AsyncImage`
/// can't do. Used for every source (with or without headers): it retries when the server
/// rate-limits, and keeps what it downloaded in memory.
struct HeaderImage<Content: View>: View {
    let url: URL?
    let headers: [String: String]
    /// Maximum size when decoding (page or cover).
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
        // If the image is already in memory it shows from the first frame, without a "loading" flicker.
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

    /// How long to wait before retrying: if the server rate-limits (429), its `Retry-After` is honoured
    /// (between 1 and 8 s), or 1.5 s more on each attempt; a bit less for other failures.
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

        // Up to 4 attempts: if the server rate-limits or the network drops for a moment, the cover
        // doesn't stay blank until the view is recreated.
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
                // Decoded off the main thread so scrolling doesn't stutter, and with a pixel limit:
                // an image with absurd dimensions is rejected instead of crashing the app.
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
                // If it was cancelled because the view went away, it isn't marked as an error or retried.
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
