# MangaReader – building and running

How to build the app **from Linux with xtool** and install it on the iPhone over USB. Tested on Fedora (Nobara).

If you only want to install it, there's no need to build: see [docs/INSTALLATION.md](docs/INSTALLATION.md).

---

## Part 1 — Prepare your Linux PC (once)

### 1. Install Swift (6.3 or later)

xtool requires Swift 6.3+ (according to its documentation). The recommended way is `swiftly`:

```bash
curl -O https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz
tar zxf swiftly-$(uname -m).tar.gz
./swiftly init --quiet-shell-followup
. "${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
hash -r
swiftly install latest
swift --version
```

If `swiftly init` reports missing dependencies on Fedora/Nobara, install them with `sudo dnf install ...` using the list it shows.

### 2. Install xtool

```bash
curl -fL "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" -o xtool
chmod +x xtool
sudo mv xtool /usr/local/bin/
xtool --help
```

If the AppImage won't open because FUSE is missing: `sudo dnf install fuse fuse-libs`.

### 3. Download Xcode.xip (only to extract the iOS SDK)

1. Sign in with your (free) Apple ID at <https://developer.apple.com/download/all/?q=Xcode>.
2. Download **Xcode 26.x `.xip`** from the **browser** (`curl` doesn't work).
3. Check that it's valid: `file ~/Downloads/Xcode_*.xip` must say `xar archive`.
   (A corrupt file can leave `xtool setup` hanging.)
4. You need several GB free for the extraction.

You don't install Xcode: xtool only extracts the iOS SDK from the `.xip`.

### 4. Configure xtool

```bash
xtool setup
```

- **Login:** choose the password option (Apple ID) if you don't have a paid Apple Developer account. The API key option is for paid accounts.
- **SDK:** when it asks for `Path to Xcode.xip`, give the file's path. Wait for it to finish.

Check with:

```bash
swift sdk list     # "darwin" must be listed
```

### 5. Connect the iPhone over USB

```bash
sudo dnf install usbmuxd libimobiledevice
sudo systemctl enable --now usbmuxd
```

On the iPhone:

1. Plug in the cable and tap **Trust** on the prompt.
2. **Settings → Privacy & Security → Developer Mode → on** (it asks to restart).

Check that the PC sees it:

```bash
xtool devices
```

---

## Part 2 — Build and run on your iPhone

```bash
cd MangaReader
```

1. **Edit `xtool.yml`** and change `bundleID` to a unique one of your own (e.g. `com.yourname.MangaReader`).
   Do the same in `project.yml` (`PRODUCT_BUNDLE_IDENTIFIER` and the background task) and in
   `MangaReader-Info.plist` (the background task, `<bundleID>.download`). A test checks that all three match.
2. Run:

```bash
xtool dev
```

It builds, signs with your Apple ID, installs over USB and opens the app. **The first build is slow** and may fail once while the SDK modules are built: run the command again.

Other useful commands:

```bash
xtool dev build            # build only
xtool dev build --ipa      # produce an .ipa
xtool devices              # list devices
xtool uninstall            # uninstall the app from the iPhone
xtool auth login           # sign in again if signing fails
```

**First time on the iPhone:** if it says "Untrusted Developer":
**Settings → General → VPN & Device Management → your Apple ID → Trust**.

**Free account:** the app expires after **7 days**. To renew it, connect the iPhone and run `xtool dev` again. Your data (library) is kept when you reinstall over it.

---

## Part 3 — Test the logic on Linux (no iPhone)

The `Sources/MangaCore` folder doesn't depend on SwiftUI, so it's tested on your PC:

```bash
swift test
```

The tests use saved responses (for example MangaDex's, in `Tests/MangaCoreTests/Fixtures.swift`), with no internet.
When a source stops working, paste the new response there and adjust the parser.

The interface (`Sources/MangaReader`) can only be tested on the iPhone: there's no simulator or previews on Linux.

### Translations

The interface is in English (the base language) and Spanish, following the device language. Every
user-facing text goes through `L("…")`, whose key is the English text itself; the Spanish version
lives in `Sources/MangaCore/Resources/es.lproj/Localizable.strings`. `swift test` fails if a key is
missing there, is no longer used, or has different format specifiers (`%@`, `%ld`). On Linux `L()`
always returns the English key, so tests don't depend on the machine's language.

---

## Part 4 — GitHub Actions

The `.github/workflows/ci.yml` workflow runs on every push to `main`, on pull requests and on `v*` tags:

| Job | Runs on | What it does |
|---|---|---|
| Tests (Linux) | Linux | Runs `swift test` |
| Secrets (gitleaks) | Linux | Scans the whole history for secrets |
| IPA (macOS) | macOS 26 | Generates a project with XcodeGen, builds it **unsigned**, checks the Info.plist, icon and translations, and uploads `MangaReader.ipa` as an artifact |
| Publish release | Linux | Only for `vX.Y.Z` tags: publishes the IPA with `SHA256SUMS` and a provenance attestation |

### Download the IPA

- **Releases:** each `vX.Y.Z` tag publishes `MangaReader-vX.Y.Z.ipa` under the repository's Releases.
- **Any run:** **Actions** tab → the run → **Artifacts** → `MangaReader-ipa` (a `.zip` with `MangaReader.ipa`).
  You can also start a run by hand with **Run workflow** (`workflow_dispatch`).

### Install the unsigned IPA from Linux

The CI IPA **isn't signed**; it's signed with your Apple ID when you install it:

```bash
xtool install MangaReader-vX.Y.Z.ipa
```

SideStore and AltStore can also sign and install it from an Apple ID.

### When to use which

- **Day to day:** `xtool dev` on your PC (faster, you see errors right away).
- **GitHub Actions:** automatic tests and published versions.

---

## Project layout

```
MangaReader/
├── Package.swift           # SwiftPM package (MangaCore and MangaReader targets)
├── xtool.yml               # xtool config (bundleID)
├── project.yml             # CI only (XcodeGen)
├── MangaReader-Info.plist  # Extra Info.plist keys for xtool (background task, languages)
├── Sources/
│   ├── MangaCore/          # Logic: models, Source protocol, MangaDex, imported sources, library, downloads
│   │   └── Resources/      # Translations (en.lproj, es.lproj)
│   └── MangaReader/        # SwiftUI interface: browse, library, detail, reader, downloads, settings
├── Tests/MangaCoreTests/   # Tests with fixtures
├── docs/                   # Source format (SOURCES.md) and example sources
└── .github/workflows/ci.yml
```

## Adding a source in code

Most sites only need a `.json` file (see below). For one that needs its own code, as MangaDex does:

1. Create `Sources/MangaCore/MySource.swift` with a `struct MySource: Source`.
2. Implement `popular`, `search`, `chapters` and `pages`.
3. Register it in `SourceRegistry` (`Source.swift`).
4. Add a fixture and a test in `Tests/MangaCoreTests`.

## Importing your own sources

Under **Settings → Imported sources → Import source** you can add a `.json` file (from Files, an https link or the clipboard) that describes how to read a manga API or website. Sources are saved in `Documents/Sources/<id>.json` and appear in the Browse picker. The format is explained in `docs/SOURCES.md`, with an example in `docs/example-mangadex.json`.

There are two kinds of source: `json` (APIs) and `html` (web pages read with CSS selectors; example in `docs/example-html.json`). Limits: https only, no JavaScript and no getting past anti-bot protection (Cloudflare). Sites that require a `Referer` on their images are handled with `imageHeaders`. `docs/SOURCES.md` explains how to check with `curl` whether a site works before writing anything.

## Background downloads

When you tap "Download", the app asks iOS 26 for a *continued task* (`BGContinuedProcessingTask`): the system shows its own progress and doesn't suspend the app while chapters download. This needs the task identifier, `<bundleID>.download`, in `MangaReader-Info.plist` (for xtool, via `infoPath` in `xtool.yml`) and in `project.yml` (for CI).

Without it the app still works, but only gets ~30 s extra when minimized. Downloads → "In progress" shows which mode is active.

## To do (next steps)

- Search filters (newest, popular, A-Z, genre).
- New chapter alerts.
- Library backup and AniList tracking.
- A custom Dynamic Island (Live Activity): needs a widget extension.
