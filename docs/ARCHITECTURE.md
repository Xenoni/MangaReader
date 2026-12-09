# Architecture

MangaReader is one Swift package with two targets. `MangaCore` holds the models, the sources, storage and
the download logic; it only imports Foundation (plus SwiftSoup), so it compiles and is tested on Linux.
`MangaReader` is the SwiftUI app on top of it and only builds for iOS.

```mermaid
flowchart TD
    subgraph App["MangaReader (SwiftUI, iOS only)"]
        Views["Views: Library, Browse,<br/>Detail, Reader, Downloads, Settings"]
        Model["AppModel"]
        BG["BackgroundDownloads<br/>DownloadNotifier"]
    end
    subgraph Core["MangaCore (Linux and iOS)"]
        Registry["SourceRegistry"]
        Sources["MangaDexSource<br/>JSONSource, HTMLSource"]
        Stores["LibraryStore, SettingsStore,<br/>SourceStore, CoverStore, DownloadStore"]
        HTTP["URLSessionClient, SourceHTTP"]
    end
    Views --> Model
    Model --> BG
    Model --> Registry --> Sources --> HTTP
    Model --> Stores
    Stores --> HTTP
```

## The app target (`Sources/MangaReader`)

- **`AppModel`** is the single observable object the views share. It owns the source registry, the
  stores and the download queue, and it is the only place that writes to them.
- **Views**: `LibraryView`, `BrowseView` (with `BrowseViewModel` for paging and search), `MangaDetailView`
  (chapters, language, download actions), `ReaderView` (the three reading modes and `ZoomablePage`),
  `DownloadsView` and `SettingsView`. `MangaGrid` is the cover grid used by the library and browse tabs.
- **Images**: `CoverImage` uses the cover saved on the device when there is one. `PageImage` shows a page
  from the network or from a downloaded file, and `HeaderImage` loads images that need extra request
  headers (for sources that set `imageHeaders`). `ImageDecoder` reads every image through ImageIO and
  scales large ones down before decoding, using the limits in `ImageLimits`.
- **`BackgroundDownloads`** asks iOS 26 for a `BGContinuedProcessingTask` so a running batch can continue
  after you leave the app, and falls back to a short background task on older systems or when the task
  isn't allowed. **`DownloadNotifier`** sets the icon badge and posts the local "downloads finished"
  notification.

## The core (`Sources/MangaCore`)

**Models.** `Manga`, `Chapter` and `Page` are plain `Codable` values. A chapter's id is unique within its
manga; the download and read-tracking code combines it with the manga's id. Read chapters are only
recorded for manga saved in the library.

**Sources.** Everything that can list and read manga conforms to the `Source` protocol: popular, search,
chapters and pages. `SourceRegistry` builds the list from MangaDex (`MangaDexSource`, native code),
`BuiltInSources` (empty in the public app) and the user's imported files. A `SourceDefinition` is the
decoded and validated JSON file; `JSONSource` reads API responses with `JSONPath`, and `HTMLSource` reads
pages with SwiftSoup through `HTMLField` (selector, attribute and regular expression). `ChapterCrawler`
walks chapter lists that are split over several pages, and generates them from a count when the source
allows it.

**Importing.** `SourceStore` validates a file before saving it and returns a `SourceImport`, which says
whether it would replace an existing source and whether it adds servers. The app shows that summary and
only saves after you confirm.

**Networking.** All requests go through `URLSessionClient`, built on a URLSession configuration that
neither stores nor sends cookies. `ResponseLimits` caps response sizes (16 MB per page or JSON response,
32 MB per chapter image, 8 MB per cover). `SourceHTTP` adds the source's headers and, when a server answers
429 (too many requests), waits and retries a few times, per host (`HostCooldown`) and following
`Retry-After` when the server sends it.

**Storage.** Everything is stored as files in the app's sandbox:

| Data | Where | Type |
|---|---|---|
| Library (saved manga and their read chapters) | `Documents/library.json` | `LibraryStore` |
| Settings | `Documents/settings.json` | `SettingsStore` |
| Imported sources | `Documents/Sources/<id>.json` | `SourceStore` |
| Covers | `Application Support/Covers` | `CoverStore` |
| Downloaded chapters (images and `meta.json`) | `Application Support/Downloads` | `DownloadStore` |

The reading mode is the only value kept in `UserDefaults`. The app doesn't sync anything. The files in
`Documents` are part of the device's normal iCloud or computer backups; covers and downloads are marked
as excluded from backups, since they can be fetched again.

**Downloads.** `DownloadPlanner` decides which chapters a batch contains ("from here", "next N unread")
and tracks its progress. `DownloadStore` downloads a chapter's pages into a temporary folder, with a
limited number of parallel requests and retries, and only moves it into place once every page is saved, so
an interrupted download never looks complete.

**Localization.** Visible text goes through `L("…")`, whose key is the English text. The strings live in
`Resources/en.lproj` and `Resources/es.lproj` inside MangaCore's resource bundle. On Linux `L()` returns the
key, which keeps the tests independent of the machine's language.

## Tests (`Tests/MangaCoreTests`)

The tests only cover MangaCore and run with `swift test` on Linux or macOS. They never touch the network:
`Fixtures.swift` and each test file hold saved responses, and a mock `HTTPClient` serves them. Beyond the
parsers, they check the import limits, the regular expression and header rules, response and image size
limits, the download store (including failures and parallelism), the library and settings files, the
license notices, the build configuration shared by xtool and XcodeGen, and the translation tables.

The SwiftUI views, the background task and notifications have no automated tests and are checked on a
device.

## Two ways to build

`xtool.yml` and `MangaReader-Info.plist` drive the xtool build (Linux or macOS). `project.yml` generates an
Xcode project with XcodeGen, which CI uses to build the release IPA on macOS. Both must agree on the bundle
ID, the background task, the icon and the languages; `BuildConfigTests` checks this.
