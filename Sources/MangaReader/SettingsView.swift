#if canImport(SwiftUI)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import MangaCore

/// Settings tab: sources, image quality and downloads.
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel

    @State private var downloadsBytes: Int64 = 0
    @State private var coversBytes: Int64 = 0
    @State private var confirmDeleteDownloads = false
    @State private var pickingFile = false
    @State private var askingForLink = false
    @State private var linkText = ""
    /// Result of the last import (success or error), shown in an alert.
    @State private var importMessage: String?
    /// A source that would replace one you already have: waits for your confirmation.
    @State private var pendingImport: SourceImport?

    var body: some View {
        NavigationStack {
            Form {
                sourceSection
                customSourcesSection
                imageSection
                downloadsSection
                aboutSection
            }
            .navigationTitle(L("Settings"))
            // Not just `.json`: when downloaded (for example from GitHub in Safari) it's often saved as text, or
            // as `.json.txt`, and would be greyed out. The content is validated on import either way.
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.json, .text, .data]) { result in
                importFile(result)
            }
            .alert(L("Import from a link"), isPresented: $askingForLink) {
                TextField("https://…", text: $linkText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(L("Import")) { importLink() }
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(L("Paste the https address of the source's .json file."))
            }
            .alert(L("Sources"), isPresented: Binding(
                get: { importMessage != nil },
                set: { if !$0 { importMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
            .alert(
                L("Replace the source?"),
                isPresented: Binding(
                    get: { pendingImport != nil },
                    set: { if !$0 { pendingImport = nil } }
                ),
                presenting: pendingImport
            ) { pending in
                Button(L("Replace"), role: .destructive) { finishImport(pending, delayed: true) }
                Button(L("Cancel"), role: .cancel) {}
            } message: { pending in
                Text(pending.replacementSummary)
            }
            .task(id: app.downloadedIDs) { await reloadSizes() }
            .confirmationDialog(
                L("Delete all downloads?"),
                isPresented: $confirmDeleteDownloads,
                titleVisibility: .visible
            ) {
                Button(L("Delete all"), role: .destructive) {
                    Task { await app.deleteAllDownloads() }
                }
            }
        }
    }

    // MARK: - Sections

    /// Sources bundled with the app: turned on or off (as in Tachiyomi).
    private var sourceSection: some View {
        let importedIDs = Set(app.customSources.map(\.id))
        return Section {
            ForEach(app.registry.sources.filter { !importedIDs.contains($0.id) }, id: \.id) { source in
                Toggle(source.name, isOn: enabledBinding(source.id))
            }
        } header: {
            Text(L("Sources"))
        } footer: {
            Text(L("Sources that are turned off don't appear in Browse. What you already saved from them (library and downloads) is still available."))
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
                        Label(L("Remove"), systemImage: "trash")
                    }
                }
            }
            Menu {
                Button {
                    pickingFile = true
                } label: {
                    Label(L("From a file…"), systemImage: "doc")
                }
                Button {
                    linkText = ""
                    askingForLink = true
                } label: {
                    Label(L("From a link…"), systemImage: "link")
                }
                Button {
                    importClipboard()
                } label: {
                    Label(L("From the clipboard"), systemImage: "doc.on.clipboard")
                }
            } label: {
                Label(L("Import source"), systemImage: "plus.circle")
            }
        } header: {
            Text(L("Imported sources"))
        } footer: {
            Text(L("A source is a .json file that describes how to read a manga API or website (format in the project's docs/SOURCES.md). Only import files from people you trust: the source decides which servers the app connects to."))
        }
    }

    private var imageSection: some View {
        Section {
            Toggle(L("Data saver"), isOn: binding(\.useDataSaver))
        } header: {
            Text(L("Images"))
        } footer: {
            Text(L("Compressed images: they use less data and downloads take less space, at slightly lower quality. Applies to chapters you open or download from now on."))
        }
    }

    private var downloadsSection: some View {
        Section {
            Stepper(
                L("Chapters at a time: %ld", app.settings.parallelChapters),
                value: binding(\.parallelChapters),
                in: AppSettings.maxParallelChaptersRange
            )
            LabeledContent(L("Downloaded chapters"), value: Self.sizeText(downloadsBytes))
            LabeledContent(L("Saved covers"), value: Self.sizeText(coversBytes))
            Button(L("Delete all downloads"), role: .destructive) {
                confirmDeleteDownloads = true
            }
            .disabled(downloadsBytes == 0)
        } header: {
            Text(L("Downloads and storage"))
        } footer: {
            Text(L("More chapters at a time downloads faster but uses more data and battery."))
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent(L("Version"), value: Self.appVersion)
            NavigationLink(L("Licenses")) {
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
                .navigationTitle(L("Licenses"))
            }
        } header: {
            Text(L("About"))
        } footer: {
            Text(L("Open source under the MIT license. The app ships no content: each source decides what it shows."))
        }
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    // MARK: - Helpers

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

    // MARK: - Importing sources

    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            importMessage = error.localizedDescription
        case .success(let url):
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                // Before reading it: if a huge file is picked by mistake, it isn't loaded into memory.
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= SourceDefinition.maxFileSize else { throw SourceDefinitionError.tooLarge }
                let data = try Data(contentsOf: url)
                handle(try app.prepareImport(data: data))
            } catch {
                importMessage = error.localizedDescription
            }
        }
    }

    private func importLink() {
        let text = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text) else {
            importMessage = L("That address isn't valid.")
            return
        }
        Task {
            do {
                handle(try await app.prepareImport(from: url))
            } catch {
                importMessage = error.localizedDescription
            }
        }
    }

    private func importClipboard() {
        guard let text = UIPasteboard.general.string, let data = text.data(using: .utf8) else {
            importMessage = L("The clipboard is empty.")
            return
        }
        do {
            handle(try app.prepareImport(data: data))
        } catch {
            importMessage = error.localizedDescription
        }
    }

    /// Saves the source, or asks for confirmation if it would replace one you already have.
    private func handle(_ pending: SourceImport) {
        if pending.needsConfirmation {
            pendingImport = pending
        } else {
            finishImport(pending, delayed: false)
        }
    }

    /// - Parameter delayed: when coming from the confirmation alert, the message waits for that alert to
    ///   close (SwiftUI doesn't show an alert while another one is closing).
    private func finishImport(_ pending: SourceImport, delayed: Bool) {
        let message: String
        do {
            let definition = try app.confirmImport(pending)
            message = pending.needsConfirmation
                ? L("Source “%@” updated.", definition.name)
                : L("Source “%@” imported.", definition.name)
        } catch {
            message = error.localizedDescription
        }
        guard delayed else {
            importMessage = message
            return
        }
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            importMessage = message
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
