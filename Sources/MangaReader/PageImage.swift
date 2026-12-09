#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore

/// Shows a reader page, from the internet or from a downloaded file.
struct PageImage: View {
    let url: URL
    /// Headers the source requires to serve the image (almost always empty).
    var headers: [String: String] = [:]

    @State private var localImage: UIImage?
    @State private var localFailed = false

    var body: some View {
        if url.isFileURL {
            localContent
                .task(id: url) { await loadLocal() }
        } else {
            // Always through HeaderImage (even if the source needs no headers): it retries when the server
            // rate-limits, instead of leaving the page in error.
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
            Text(L("The page couldn't be loaded"))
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
