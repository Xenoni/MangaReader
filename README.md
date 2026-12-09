<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/banner-dark.svg">
    <img src="docs/media/banner-light.svg" width="100%" alt="MangaReader: a native manga reader for iPhone and iPad, with offline reading and importable sources. It builds on Linux.">
  </picture>
</h1>

<p align="center">
  <a href="https://github.com/Xenoni/MangaReader/releases/latest"><img src="https://img.shields.io/github/v/release/Xenoni/MangaReader?sort=semver&label=release&color=3d3d3d" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/iOS-17%2B-3d3d3d?logo=apple&logoColor=white" alt="Requires iOS 17 or later">
  <img src="https://img.shields.io/badge/Swift-6-3d3d3d?logo=swift&logoColor=white" alt="Swift 6">
  <a href="https://github.com/Xenoni/MangaReader/actions/workflows/ci.yml"><img src="https://github.com/Xenoni/MangaReader/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Xenoni/MangaReader?color=3d3d3d" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://github.com/Xenoni/MangaReader/releases/latest"><b>Download the latest IPA</b></a>
  &nbsp;·&nbsp; <a href="docs/INSTALLATION.md">Install guide</a>
  &nbsp;·&nbsp; <a href="docs/SOURCES.md">Source format</a>
  &nbsp;·&nbsp; <a href="#building-from-source">Build on Linux</a>
  &nbsp;·&nbsp; <a href="README.es.md">Español</a>
</p>

MangaReader is a manga reader for iPhone and iPad, written in SwiftUI. You can browse and search
MangaDex, keep a library, read in vertical or paged mode and download chapters to read offline. Other
sites can be added with a JSON file that describes their API or pages, without writing code. The whole
app builds on Linux with [xtool](https://github.com/xtool-org/xtool), so you don't need a Mac to work on it.

The interface is in English and Spanish and follows the device language. There's no account, server
or tracking of its own: everything you save stays on the device.

<p align="center">
  <img src="docs/media/screenshots/iphone-browse.webp" width="32%" alt="Browse tab showing the demo source: a grid of four original demo covers">
  <img src="docs/media/screenshots/iphone-details.webp" width="32%" alt="A series page: cover, status and summary, the chapter language picker and the chapter list">
  <img src="docs/media/screenshots/iphone-reader.webp" width="32%" alt="Vertical reader on a page of the demo chapter, with the mode picker at the top and previous and next buttons at the bottom">
</p>
<p align="center">
  <img src="docs/media/screenshots/iphone-reader-paged.webp" width="32%" alt="Paged reader, right to left, on the first page of the demo chapter, with the page counter at 1 of 6">
  <img src="docs/media/screenshots/iphone-downloads.webp" width="32%" alt="Downloads tab listing two saved chapters with their size and the total space used">
  <img src="docs/media/screenshots/iphone-settings.webp" width="32%" alt="Settings: MangaDex toggle, source import, data saver and download options">
</p>
<p align="center"><sub>iPhone, dark mode. Browse and the reader show the demo source; covers and summaries of third-party series are pixelated.</sub></p>

## Features

**Reading**

- Three reading modes: vertical scroll (webtoon), pages right to left, and pages left to right. The app
  remembers the one you used last.
- Pinch to zoom up to 4×, double tap to switch between fit and 2.5×, and drag a zoomed page around.
- Tap to show or hide the controls. They hold the mode picker, the previous and next chapter buttons and,
  in paged mode, the page number.
- For manga in your library, a chapter counts as read once you reach its last page, and read chapters
  get a checkmark in the list.

**Library and chapters**

- Save a manga with the heart button. The library shows your saved manga as a grid of covers, and the
  covers are kept on the device so they also show offline.
- Each manga has its own chapter language, picked from the ones the source offers. By default it's the
  device language, then English.
- Titles also follow the device language when the source has translated titles (MangaDex does).
- Chapters can be sorted newest or oldest first. Without a connection, the list falls back to the
  chapters you downloaded.

**Downloads**

- Swipe a chapter to download, cancel or delete it, or to download it and every chapter after it. You can
  also select several chapters, download everything pending, or grab the next 5, 10 or 25 unread ones.
- The Downloads tab shows the active queue with progress, the saved chapters and the space they use.
  Chapters can be deleted one by one, in a selection or all at once.
- Between 1 and 4 chapters download at the same time (2 by default).
- On iOS 26 and later, downloads keep going after you leave the app, with the system's own progress
  indicator. Older versions get about 30 extra seconds. If you allow notifications, the app icon shows
  how many chapters are left, and you get a notification when a batch finishes while you're elsewhere.
- Data saver asks MangaDex for its compressed images, which use less data and less space.

**Sources**

- [MangaDex](https://mangadex.org) is built in and uses its public API. It lists titles rated safe and
  suggestive.
- Other sites can be added as JSON or HTML sources, imported from a file, an https link or the clipboard
  ([more below](#importable-sources)). Each source can be turned on or off without losing what you saved
  from it.

## Requirements

| | |
|---|---|
| To install | iOS or iPadOS 17.0 or later |
| Background downloads | iOS 26 or later, with an IPA built against the iOS 26 SDK (every release since v1.0.1). Earlier versions fall back to about 30 seconds. |
| Tested on | An iPhone on iOS 27.2, installed with xtool |
| Not tested yet | iPad (the build targets it, in every orientation), iOS 17 to 25, and installs through SideStore or AltStore |

On iPhone the app runs in portrait only. Building on Linux produces a normal iOS app; MangaReader doesn't
run as a Linux desktop app.

## Installation

Each [release](https://github.com/Xenoni/MangaReader/releases/latest) includes an unsigned
`MangaReader-vX.Y.Z.ipa`. iOS only runs signed apps, so the tool you install it with signs it with your
Apple ID:

- **[SideStore](https://docs.sidestore.io)** installs and refreshes apps from the iPhone itself, after a
  one-time setup with a computer.
- **[AltStore](https://faq.altstore.io)** works the same way but refreshes through AltServer, running on a
  Mac or Windows PC on the same network.
- **[xtool](https://github.com/xtool-org/xtool)** installs over USB from Linux or macOS:
  `xtool install MangaReader-vX.Y.Z.ipa`.

With a free Apple ID the signature lasts 7 days, and only 3 sideloaded apps can be active at once. If the
signature expires the app stops opening until you refresh or reinstall it. To update, install the new
IPA with the same tool and Apple ID you used before; your library, downloads and sources are kept.
Switching tools can create a separate copy of the app with empty data.
[docs/INSTALLATION.md](docs/INSTALLATION.md) has the step-by-step guide for each method.

<details>
<summary><b>Verifying a download</b></summary>

The IPAs are built by the [CI workflow](.github/workflows/ci.yml) from a signed `v*` tag, and each release
comes with a `SHA256SUMS` file and a
[GitHub artifact attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds).
With both files in the same folder:

```bash
sha256sum -c SHA256SUMS
gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
```

The first command confirms the file wasn't corrupted or changed after it was published. The second, which
needs the [GitHub CLI](https://cli.github.com), confirms it was built by this repository's workflow and
shows the exact commit. Neither of them proves the code has no bugs or vulnerabilities; they only tell you
the IPA matches the published source.

</details>

## Importable sources

Besides MangaDex, MangaReader can read sites described by a small JSON file. A source says where to fetch
the popular list, the search results, a manga's chapters and a chapter's pages, and how to pick the fields
out of each response:

- `json` sources read an API, using paths like `data.0.attributes.title` or templates like
  `{id}/{slug}`.
- `html` sources read regular web pages with CSS selectors (parsed by
  [SwiftSoup](https://github.com/scinfu/SwiftSoup)) and, where needed, regular expressions.

A trimmed version of [docs/example-html.json](docs/example-html.json), which points to a demo domain:

```json
{
  "id": "example-html",
  "name": "HTML example",
  "type": "html",
  "baseURL": "https://mangas.example.org",
  "popular": {
    "url": "/manga/page/{page}",
    "list": "#book_list > div.item",
    "id": "div.wrap_img a@href => /manga/([^/?#]+)",
    "title": "h3.title a",
    "cover": ".wrap_img img@src"
  },
  "chapters": { "url": "/manga/{id}", "list": "div.chapters tr[data-jump]", "id": "div.chapter a@href => /(c[^/?#]+)$" },
  "pages": { "url": "/manga/{mangaID}/{id}", "regex": "'(https?://[^']+)'" }
}
```

Sources are imported from **Settings › Imported sources**. Before saving one, the app validates it: https
addresses only, a 200 KB file limit, a list of headers that aren't allowed (cookies and credentials among
them) and a check that rejects regular expressions that could freeze the app. If a new file would replace
a source you already have, the app asks first and points out any new servers it would contact.

A source is a description, not a program. It can't run code, and the app doesn't run the sites'
JavaScript, so pages that build their content with scripts, or that sit behind bot protection such as
Cloudflare's checks, won't work. The app doesn't send or store cookies either. Keep in mind that an
imported source decides which servers the app talks to, so only import files from people you trust.

The full format, a quick `curl` test to see whether a site can work, and the exact limits are in
[docs/SOURCES.md](docs/SOURCES.md). This repository doesn't publish sources for specific sites; only
MangaDex is included. [docs/demo](docs/demo) holds a small working source with original art, used for
the screenshots, which you can import to try the reader without picking a site.

## Building from source

MangaReader is a Swift package. On Linux, [xtool](https://github.com/xtool-org/xtool) builds it with the
iOS SDK taken from Xcode, signs it with your Apple ID and installs it over USB, so a Mac is never needed.
[SETUP.md](SETUP.md) walks through every step; in short, you need:

- Swift 6.3 or later (xtool's requirement), installed with [swiftly](https://www.swift.org/install/linux/).
- xtool, and an `Xcode.xip` downloaded from Apple with a free Apple ID. `xtool setup` extracts the iOS
  SDK from it; Xcode itself isn't installed, and nothing from the SDK is stored in this repository.
- A free or paid Apple ID to sign the app.
- An iPhone or iPad connected over USB, with Developer Mode on. On Fedora that also means `usbmuxd`
  and `libimobiledevice`.

```bash
git clone https://github.com/Xenoni/MangaReader.git
cd MangaReader
# Change bundleID in xtool.yml to one of your own first (see SETUP.md).
xtool dev                # build, sign, install and launch on the connected device
xtool dev build --ipa    # or only build an .ipa
```

On macOS you can use xtool the same way, or the Xcode project that CI uses: install
[XcodeGen](https://github.com/yonaskolb/XcodeGen), run `xcodegen generate` and open
`MangaReader.xcodeproj`. CI builds every release this way, on macOS with Xcode 26.

### Tests

The logic lives in `Sources/MangaCore` and doesn't depend on SwiftUI, so it builds and runs its tests on
plain Linux or macOS, with no device and no network (the tests use saved responses):

```bash
swift test
```

That covers the source parsers, the import checks and limits, downloads, the library, settings and the
translations. The SwiftUI views in `Sources/MangaReader` only run on a device; there's no simulator on
Linux.

## How it's put together

```mermaid
flowchart TD
    UI["SwiftUI views"] --> Model["AppModel"]
    Model --> Registry["SourceRegistry"]
    Registry --> MangaDex["MangaDexSource"]
    Registry --> Imported["JSONSource / HTMLSource"]
    Model --> Stores["Library, settings,<br/>covers, downloads"]
    Model --> Background["Background downloads<br/>(iOS 26)"]
    MangaDex --> Net["URLSession<br/>(no cookies)"]
    Imported --> Net
```

`AppModel` holds the app's state and is the only thing the views talk to. Sources share one `Source`
protocol, so the views don't know whether a list comes from MangaDex or from an imported file. Everything
below `AppModel` is in MangaCore and is covered by the Linux tests, except the background download task,
which needs iOS. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) goes through the modules and where each kind
of data is stored.

## Privacy

The app has no analytics, ads or crash reporting, and its only dependency is SwiftSoup. It connects to
the MangaDex API and image servers while you use MangaDex, and to whatever servers your imported sources
point to. Those servers see your IP address and what you browse or read through them. Your library,
settings, sources, covers and downloads are stored in the app's own folders on the device. Notifications
are local; there's no push server.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/Xenoni/MangaReader/issues). Pull
requests go through [review](https://github.com/Xenoni/MangaReader/pulls) and need `swift test` to pass;
[CONTRIBUTING.md](CONTRIBUTING.md) has the rules. Some ways to help:

- Test on devices and iOS versions that haven't been tried yet (iPad, iOS 17 to 25, SideStore and
  AltStore installs) and report what you find.
- Fix reader or download bugs, ideally with a test using a saved response.
- Translate the app: every visible string is keyed by its English text, and the Spanish table in
  `Sources/MangaCore/Resources/es.lproj` shows the format. `LocalizationTests` checks that table against
  the code and can be extended to a new one.

Please report security problems privately, as described in [SECURITY.md](SECURITY.md).

## Disclaimer

MangaReader is a reader. It doesn't host, upload or distribute manga, and this repository contains none.
What you can read depends on the sources you use, and each one comes with its provider's own terms,
licenses and permissions. Checking that a source allows this kind of use is up to whoever writes or
imports it. MangaReader isn't affiliated with MangaDex or any other site.

## License

MangaReader is released under the [MIT License](LICENSE). It uses
[SwiftSoup](https://github.com/scinfu/SwiftSoup) (MIT); see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The app shows both licenses under
**Settings › About › Licenses**.
