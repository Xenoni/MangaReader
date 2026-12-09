# Contributing

Thanks for your interest. This is a small personal project: before a large change, open an issue to
discuss it.

## Rules

- **Every change goes through a pull request** reviewed by the maintainer (see `.github/CODEOWNERS`).
  The `main` branch doesn't allow force pushes.
- **Tests must pass:** `swift test` on Linux or macOS. If you change how a website or an API is
  read, add a test with a saved response (no internet).
- **User-facing text** goes through `L("…")` with the English text as the key, and its Spanish
  translation goes in `Sources/MangaCore/Resources/es.lproj/Localizable.strings` (a test checks that
  every key is translated).
- **No new dependencies** without discussing them first. Versions are pinned in `Package.swift`
  (exact version) and `Package.resolved` (commit).
- **No secrets or personal data**: keys, certificates (`.p12`, `.mobileprovision`), email addresses
  or paths from your machine. CI scans the whole history with gitleaks; you can do the same before
  every commit by enabling the hook:

  ```bash
  git config core.hooksPath .githooks   # requires gitleaks
  ```

- **GitHub Actions workflows:** only GitHub's own actions (`actions/*`) pinned to a full commit,
  read-only permissions except where writing is needed, no `pull_request_target`, and downloaded
  tools are checked against their SHA-256.
- **New sources built into the app:** only from sites that allow this use (a public API whose terms
  permit it). For any other site, publish your source as a separate JSON file: the app can import it.

## Security

Security problems don't go in public issues: see [SECURITY.md](SECURITY.md).
