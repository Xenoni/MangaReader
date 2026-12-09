# MangaReader

A manga reader for iPhone and iPad, written in Swift/SwiftUI and buildable **from Linux** with
[xtool](https://github.com/xtool-org/xtool).

- Library, vertical or paged reader, downloads for offline reading (also in the background),
  per-manga chapter languages and data saver.
- **Importable sources:** a JSON file describes how to read an API or a website (CSS selectors and
  regular expressions, no code). Format and examples in [docs/SOURCES.md](docs/SOURCES.md).
- Only **MangaDex** is built in, through its public API.
- The interface is in English and Spanish, following the device language.

> **The app neither includes nor hosts any content.** This repository doesn't publish sources for
> specific sites: each person is responsible for the sources they import and for the site allowing
> that use.

## Install

Every version published under [Releases](https://github.com/Xenoni/MangaReader/releases) ships an
**unsigned** IPA, `SHA256SUMS` and a GitHub Actions provenance attestation. It's signed with your
Apple ID when you install it, for example with:

- **SideStore:** installs from the iPhone itself and renews the signature in the background every 7 days.
- **AltStore:** the same, renewing from AltServer on a computer on the same network.
- **xtool:** `xtool install MangaReader-vX.Y.Z.ipa` with the iPhone connected over USB.

With a free Apple ID the app expires after 7 days unless it's renewed; your data is kept when you
reinstall over it. Before installing, check that the IPA is the published one:

```bash
sha256sum -c SHA256SUMS
gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
```

## Build

From Linux with xtool, or on macOS: see [SETUP.md](SETUP.md). The logic (`Sources/MangaCore`) is
tested on Linux without an iPhone:

```bash
swift test
```

## Security and contributing

- Security reports: privately, as described in [SECURITY.md](SECURITY.md).
- How to contribute: [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). Uses [SwiftSoup](https://github.com/scinfu/SwiftSoup) (MIT); see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The app shows both licenses under
**Settings › About**.
