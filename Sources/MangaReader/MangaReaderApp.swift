#if canImport(SwiftUI)
import SwiftUI

@main
struct MangaReaderApp: App {
    @StateObject private var model = AppModel()

    init() {
        // iOS exige registrar las tareas de segundo plano al arrancar.
        BackgroundDownloads.shared.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $app.selectedTab) {
            LibraryView()
                .tabItem { Label("Biblioteca", systemImage: "books.vertical") }
                .tag(AppTab.library)
            BrowseView()
                .tabItem { Label("Buscar", systemImage: "magnifyingglass") }
                .tag(AppTab.browse)
            DownloadsView()
                .tabItem { Label("Descargas", systemImage: "arrow.down.circle") }
                .tag(AppTab.downloads)
                .badge(app.downloading.count)
            SettingsView()
                .tabItem { Label("Ajustes", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                BackgroundDownloads.shared.appMovedToBackground(hasWork: !app.downloading.isEmpty)
            case .active:
                BackgroundDownloads.shared.appBecameActive()
            default:
                break
            }
        }
        .alert("Descargas", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(app.downloadError ?? "")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { app.downloadError != nil },
            set: { isPresented in
                if !isPresented { app.downloadError = nil }
            }
        )
    }
}
#endif
