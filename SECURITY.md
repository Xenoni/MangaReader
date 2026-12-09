# Security

## How to report a problem

Report it privately, from GitHub: **Security › Report a vulnerability** in this repository. Don't
open a public issue for it.

Say which part is affected (the app, the `MangaCore` core, the source format, CI), what an attacker
could do and how to reproduce it. The project is maintained by one person in their spare time, so
the answer may take a while. The fix ships in the next version and you're credited, unless you'd
rather not be.

Only the latest version is supported.

## In scope

- The app's code (`Sources/MangaReader`) and the core (`Sources/MangaCore`): networking, HTML and
  JSON parsing, imported source files, downloads and the library.
- The GitHub Actions workflow and the IPAs published with each version (Releases).

Out of scope: the websites the app reads from, sources published by other people, xtool, SideStore,
AltStore and iOS.

## Good to know

- **Only install IPAs from this repository's releases.** They're built by GitHub Actions from a tag
  and carry a provenance attestation. You can check it with:

  ```bash
  gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
  ```

  and the checksum with `sha256sum -c SHA256SUMS`. The IPA isn't signed: the tool you install it
  with signs it with your Apple ID.
- **An imported source decides which servers the app connects to.** Only import files from people
  you trust. What a source can and can't do, and the limits the app enforces, are described in
  [docs/SOURCES.md](docs/SOURCES.md#security-what-an-imported-source-can-do).
