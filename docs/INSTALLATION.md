# Installing MangaReader

MangaReader isn't on the App Store or TestFlight. Each release on GitHub ships an unsigned IPA, and you
install it with a sideloading tool that signs it with your own Apple ID. This page covers the three
tools that can do that, what a free Apple ID allows, and how updates work. To build the app yourself
instead, see [SETUP.md](../SETUP.md).

## Before you start

- An iPhone or iPad on iOS or iPadOS 17.0 or later. Background downloads need iOS 26 or later.
- An Apple ID. A free one works; it doesn't need to be the one signed in on the device, and some people
  use a separate account for sideloading.
- Developer Mode turned on in **Settings › Privacy & Security › Developer Mode**. iOS asks for it before it
  opens an app signed this way, and turning it on requires a restart.
- The IPA: open the [latest release](https://github.com/Xenoni/MangaReader/releases/latest) and download
  `MangaReader-vX.Y.Z.ipa` from its Assets. The `SHA256SUMS` file next to it is only needed to
  [verify the download](#verifying-the-ipa).

## What a free Apple ID allows

Apple limits apps signed with a free account. The signature lasts 7 days; after that the app doesn't open
until it's refreshed or reinstalled, and your data stays on the device in the meantime. Only 3 apps signed
this way can be active at the same time, and SideStore or AltStore count as one of them. Each account can
also register about 10 app IDs per week. A paid Apple Developer account removes these limits and signs for
a year.

## SideStore

[SideStore](https://sidestore.io) installs and refreshes apps from the device itself, without a computer
nearby once it's set up. The first install does need a computer, to put SideStore on the device and create
a pairing file; follow the official [SideStore documentation](https://docs.sidestore.io), which is kept up to
date as the setup changes.

Once SideStore works:

1. Download the IPA on the iPhone (from Safari, save it to Files).
2. In SideStore, open **My Apps**, tap **+** and choose the IPA.
3. Refresh MangaReader from **My Apps** before its 7 days run out. SideStore can try to refresh in the
   background, but iOS doesn't guarantee it, so check the remaining days now and then.

## AltStore

[AltStore](https://altstore.io) is similar, but refreshes through AltServer, which runs on a Mac or a
Windows PC. This applies to classic AltStore; AltStore PAL, available in the EU, is a different app and
doesn't sideload IPAs this way. Follow the [AltStore FAQ](https://faq.altstore.io) to install AltServer
and AltStore, then:

1. Download the IPA on the iPhone and save it to Files.
2. In AltStore, open **My Apps**, tap **+** and choose the IPA.
3. Keep AltServer running on the same Wi-Fi network as the iPhone so it can refresh the app, or refresh by
   hand from **My Apps** while connected.

## xtool (USB, from Linux or macOS)

[xtool](https://github.com/xtool-org/xtool) installs the IPA over a USB cable. You need xtool installed
and signed in to your Apple ID (`xtool auth login`), and the device paired and trusted; steps 2, 4 and 5 of
[SETUP.md](../SETUP.md#part-1--prepare-your-linux-pc-once) explain how. Then, with the device connected:

```bash
xtool install MangaReader-vX.Y.Z.ipa
```

xtool doesn't refresh apps on its own. To renew the 7 days, connect the device and run the same command
again; installing over the existing app keeps its data.

## Updating

Install the new IPA with the same tool and the same Apple ID you used before. It replaces the app and
keeps your library, downloads, imported sources and settings. Two things can get in the way:

- SideStore and AltStore usually give the app a modified bundle ID, and xtool uses the one in the IPA.
  Moving from one tool to another can therefore install a second, empty copy instead of updating the
  first one. Your data isn't moved between copies.
- Deleting the app from the home screen deletes its data, including downloaded chapters.

## Background downloads and sideloading tools

On iOS 26 and later the app asks the system for a background task named `<bundle ID>.download`, which
must also be listed in the app's Info.plist. The release IPA lists `com.xenon.MangaReader.download`. If a
tool changes the bundle ID while signing, the two may no longer match; the app then notices and keeps
downloading in the limited mode, with about 30 seconds after you leave it. This has only been tested with
xtool so far. **Downloads › In progress** shows which mode is active.

## Verifying the IPA

Releases are built by GitHub Actions from a signed tag and come with a `SHA256SUMS` file and a
[GitHub artifact attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds).
On a computer, with the IPA and `SHA256SUMS` in the same folder:

```bash
sha256sum -c SHA256SUMS            # on macOS: shasum -a 256 -c SHA256SUMS
gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
```

The checksum shows that the file is the one that was published. The attestation, checked with the
[GitHub CLI](https://cli.github.com), shows that this repository's workflow built it and from which commit.
Together they tell you the IPA matches the public source code; they don't say anything about whether that
code is free of bugs or vulnerabilities.

## Troubleshooting

- **"Untrusted Developer" when opening the app** (xtool): go to **Settings › General › VPN & Device
  Management**, tap your Apple ID and trust it.
- **The app stopped opening after a week**: the signature expired. Refresh it in SideStore or AltStore, or
  run `xtool install` again.
- **"Maximum number of apps" or app ID errors**: the free account limits above were reached. Remove an app
  you no longer need from the sideloading tool, or wait for the weekly app ID limit to reset.
