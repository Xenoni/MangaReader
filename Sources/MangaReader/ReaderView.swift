#if canImport(SwiftUI)
import SwiftUI
import MangaCore

enum ReadingMode: String, CaseIterable, Identifiable {
    case webtoon
    case pagedRTL
    case pagedLTR

    var id: String { rawValue }

    var label: String {
        switch self {
        case .webtoon: return "Vertical (webtoon)"
        case .pagedRTL: return "Páginas (der → izq)"
        case .pagedLTR: return "Páginas (izq → der)"
        }
    }
}

struct ReaderView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let manga: Manga
    /// Todos los capítulos en orden ascendente (para anterior / siguiente).
    let chapters: [Chapter]

    @State private var chapter: Chapter
    @State private var pages: [Page] = []
    @State private var pageIndex = 0
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showControls = true
    @AppStorage("readingMode") private var modeRaw = ReadingMode.webtoon.rawValue

    init(manga: Manga, chapters: [Chapter], start: Chapter) {
        self.manga = manga
        self.chapters = chapters
        _chapter = State(initialValue: start)
    }

    private var mode: ReadingMode { ReadingMode(rawValue: modeRaw) ?? .webtoon }
    private var currentIndex: Int? { chapters.firstIndex(of: chapter) }
    private var previousChapter: Chapter? {
        guard let index = currentIndex, index > 0 else { return nil }
        return chapters[index - 1]
    }
    private var nextChapter: Chapter? {
        guard let index = currentIndex, index + 1 < chapters.count else { return nil }
        return chapters[index + 1]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            content
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) { showControls.toggle() }
                }

            if showControls {
                controls
            }
        }
        .statusBarHidden(!showControls)
        .task(id: chapter.id) { await loadPages() }
    }

    // MARK: - Contenido

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView().tint(.white)
        } else if let errorMessage {
            VStack(spacing: 12) {
                Text(errorMessage)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Button("Reintentar") { Task { await loadPages() } }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
        } else if pages.isEmpty {
            Text("Este capítulo no tiene páginas.").foregroundStyle(.white)
        } else {
            switch mode {
            case .webtoon:
                webtoonView
            case .pagedRTL:
                pagedView(pages: Array(pages.reversed()))
            case .pagedLTR:
                pagedView(pages: pages)
            }
        }
    }

    private var webtoonView: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(pages) { page in
                    PageImage(url: page.url, headers: page.headers)
                    .onAppear {
                        if page.index == pages.last?.index { markRead() }
                    }
                }
            }
        }
    }

    private func pagedView(pages displayed: [Page]) -> some View {
        TabView(selection: $pageIndex) {
            ForEach(displayed) { page in
                ZoomablePage(url: page.url, headers: page.headers)
                    .tag(page.index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .onChange(of: pageIndex) { _, newValue in
            if newValue == pages.last?.index { markRead() }
        }
    }

    // MARK: - Controles

    private var controls: some View {
        VStack {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(app.title(of: manga)).font(.footnote).lineLimit(1)
                    Text(chapter.displayName).font(.caption).foregroundStyle(.secondary)
                }

                Spacer()

                Picker("Modo", selection: $modeRaw) {
                    ForEach(ReadingMode.allCases) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            Spacer()

            HStack {
                Button("Anterior") {
                    if let previousChapter { chapter = previousChapter }
                }
                .disabled(previousChapter == nil)

                Spacer()

                if !pages.isEmpty, mode != .webtoon {
                    Text("\(pageIndex + 1) / \(pages.count)")
                        .font(.footnote.monospacedDigit())
                }

                Spacer()

                Button("Siguiente") {
                    if let nextChapter { chapter = nextChapter }
                }
                .disabled(nextChapter == nil)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .transition(.opacity)
    }

    // MARK: - Datos

    private func loadPages() async {
        isLoading = true
        errorMessage = nil
        pages = []
        do {
            let loaded: [Page]
            if let local = await app.downloads.localPages(for: chapter, of: manga) {
                loaded = local
            } else {
                loaded = try await app.source(for: manga).pages(for: chapter)
            }
            pages = loaded
            pageIndex = loaded.first?.index ?? 0
        } catch {
            if !(error is CancellationError) {
                errorMessage = error.localizedDescription
            }
        }
        isLoading = false
    }

    private func markRead() {
        Task { await app.markRead(chapter, in: manga) }
    }
}

/// Página con zoom y arrastre.
/// - Pellizcar: ampliar hasta 4x (el zoom se mantiene al soltar).
/// - Arrastrar: mover la página ampliada (solo si hay zoom; sin zoom, el gesto cambia de página).
/// - Doble toque: alternar entre tamaño normal y 2.5x.
struct ZoomablePage: View {
    let url: URL
    var headers: [String: String] = [:]

    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero

    private let maxScale: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            PageImage(url: url, headers: headers)
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(scale)
            .offset(offset)
            // Con zoom, el arrastre mueve la imagen. Sin zoom se desactiva para que
            // el TabView pueda pasar de página.
            .gesture(drag(in: geo.size), including: scale > 1 ? .all : .subviews)
            .simultaneousGesture(magnify(in: geo.size))
            .onTapGesture(count: 2) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if scale > 1 {
                        resetZoom()
                    } else {
                        scale = 2.5
                        baseScale = 2.5
                    }
                }
            }
        }
    }

    private func magnify(in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(baseScale * value.magnification, 1), maxScale)
                offset = clamped(offset, in: size)
            }
            .onEnded { _ in
                if scale <= 1.01 {
                    withAnimation(.easeInOut(duration: 0.2)) { resetZoom() }
                } else {
                    baseScale = scale
                    baseOffset = offset
                }
            }
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let proposed = CGSize(
                    width: baseOffset.width + value.translation.width,
                    height: baseOffset.height + value.translation.height
                )
                offset = clamped(proposed, in: size)
            }
            .onEnded { _ in
                baseOffset = offset
            }
    }

    /// Limita el desplazamiento para que no se pueda sacar la página de la pantalla.
    private func clamped(_ value: CGSize, in size: CGSize) -> CGSize {
        let maxX = max(0, size.width * (scale - 1) / 2)
        let maxY = max(0, size.height * (scale - 1) / 2)
        return CGSize(
            width: min(max(value.width, -maxX), maxX),
            height: min(max(value.height, -maxY), maxY)
        )
    }

    private func resetZoom() {
        scale = 1
        baseScale = 1
        offset = .zero
        baseOffset = .zero
    }
}
#endif
