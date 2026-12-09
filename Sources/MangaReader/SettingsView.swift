#if canImport(SwiftUI)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import MangaCore

/// Pestaña Ajustes: fuentes, calidad de imagen y descargas.
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel

    @State private var downloadsBytes: Int64 = 0
    @State private var coversBytes: Int64 = 0
    @State private var confirmDeleteDownloads = false
    @State private var pickingFile = false
    @State private var askingForLink = false
    @State private var linkText = ""
    /// Resultado de la última importación (éxito o error), mostrado en una alerta.
    @State private var importMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                sourceSection
                customSourcesSection
                imageSection
                downloadsSection
                aboutSection
            }
            .navigationTitle("Ajustes")
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.json]) { result in
                importFile(result)
            }
            .alert("Importar desde un enlace", isPresented: $askingForLink) {
                TextField("https://…", text: $linkText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Importar") { importLink() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Pega la dirección https del archivo .json de la fuente.")
            }
            .alert("Fuentes", isPresented: Binding(
                get: { importMessage != nil },
                set: { if !$0 { importMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
            .task(id: app.downloadedIDs) { await reloadSizes() }
            .confirmationDialog(
                "¿Borrar todas las descargas?",
                isPresented: $confirmDeleteDownloads,
                titleVisibility: .visible
            ) {
                Button("Borrar todo", role: .destructive) {
                    Task { await app.deleteAllDownloads() }
                }
            }
        }
    }

    // MARK: - Secciones

    /// Fuentes que vienen en la app: se activan o desactivan (como en Tachiyomi).
    private var sourceSection: some View {
        let importedIDs = Set(app.customSources.map(\.id))
        return Section {
            ForEach(app.registry.sources.filter { !importedIDs.contains($0.id) }, id: \.id) { source in
                Toggle(source.name, isOn: enabledBinding(source.id))
            }
        } header: {
            Text("Fuentes")
        } footer: {
            Text("Las fuentes desactivadas no aparecen en Buscar. Lo que ya guardaste de ellas (biblioteca y descargas) sigue disponible.")
        }
    }

    private var customSourcesSection: some View {
        Section {
            ForEach(app.customSources) { definition in
                Toggle(isOn: enabledBinding(definition.id)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(definition.name)
                        Text(definition.baseURL)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .swipeActions {
                    Button(role: .destructive) {
                        app.removeSource(id: definition.id)
                    } label: {
                        Label("Quitar", systemImage: "trash")
                    }
                }
            }
            Menu {
                Button {
                    pickingFile = true
                } label: {
                    Label("Desde un archivo…", systemImage: "doc")
                }
                Button {
                    linkText = ""
                    askingForLink = true
                } label: {
                    Label("Desde un enlace…", systemImage: "link")
                }
                Button {
                    importClipboard()
                } label: {
                    Label("Desde el portapapeles", systemImage: "doc.on.clipboard")
                }
            } label: {
                Label("Importar fuente", systemImage: "plus.circle")
            }
        } header: {
            Text("Fuentes importadas")
        } footer: {
            Text("Una fuente es un archivo .json que describe cómo leer una API o una web de manga (formato en docs/FUENTES.md del proyecto). Importa solo archivos de personas de confianza: la fuente decide a qué servidores se conecta la app.")
        }
    }

    private var imageSection: some View {
        Section {
            Toggle("Ahorro de datos", isOn: binding(\.useDataSaver))
        } header: {
            Text("Imágenes")
        } footer: {
            Text("Imágenes comprimidas: gastan menos datos y las descargas ocupan menos espacio, con algo menos de calidad. Se aplica a los capítulos que abras o descargues desde ahora.")
        }
    }

    private var downloadsSection: some View {
        Section {
            Stepper(
                "Capítulos a la vez: \(app.settings.parallelChapters)",
                value: binding(\.parallelChapters),
                in: AppSettings.maxParallelChaptersRange
            )
            LabeledContent("Capítulos descargados", value: Self.sizeText(downloadsBytes))
            LabeledContent("Portadas guardadas", value: Self.sizeText(coversBytes))
            Button("Borrar todas las descargas", role: .destructive) {
                confirmDeleteDownloads = true
            }
            .disabled(downloadsBytes == 0)
        } header: {
            Text("Descargas y espacio")
        } footer: {
            Text("Más capítulos a la vez baja más rápido pero usa más red y batería.")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Versión", value: Self.appVersion)
            NavigationLink("Licencias") {
                List(Licenses.all) { entry in
                    NavigationLink(entry.name) {
                        ScrollView {
                            Text(entry.text)
                                .font(.footnote.monospaced())
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        }
                        .navigationTitle(entry.name)
                        .navigationBarTitleDisplayMode(.inline)
                    }
                }
                .navigationTitle("Licencias")
            }
        } header: {
            Text("Acerca de")
        } footer: {
            Text("Código abierto con licencia MIT. La app no trae contenido: cada fuente decide qué muestra.")
        }
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    // MARK: - Ayudas

    private func enabledBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { app.isSourceEnabled(id) },
            set: { app.setSource(id, enabled: $0) }
        )
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { app.settings[keyPath: keyPath] },
            set: { value in app.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }

    // MARK: - Importar fuentes

    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            importMessage = error.localizedDescription
        case .success(let url):
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let definition = try app.importSource(data: data)
                importMessage = "Fuente «\(definition.name)» importada."
            } catch {
                importMessage = error.localizedDescription
            }
        }
    }

    private func importLink() {
        let text = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text) else {
            importMessage = "Esa dirección no es válida."
            return
        }
        Task {
            do {
                let definition = try await app.importSource(from: url)
                importMessage = "Fuente «\(definition.name)» importada."
            } catch {
                importMessage = error.localizedDescription
            }
        }
    }

    private func importClipboard() {
        guard let text = UIPasteboard.general.string, let data = text.data(using: .utf8) else {
            importMessage = "El portapapeles está vacío."
            return
        }
        do {
            let definition = try app.importSource(data: data)
            importMessage = "Fuente «\(definition.name)» importada."
        } catch {
            importMessage = error.localizedDescription
        }
    }

    private func reloadSizes() async {
        downloadsBytes = await app.downloads.totalSizeBytes()
        coversBytes = await app.covers.totalSizeBytes()
    }

    private static func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
#endif
