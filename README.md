<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/plebeian-logo.svg">
    <img src="assets/brand/plebeian-logo-dark.svg" width="380" alt="Plebeian">
  </picture>
</p>

<p align="center">
  <a href="#download">Download</a> ·
  <a href="#plebeian-links">Deep links</a> ·
  <a href="#building-from-source">Build from source</a> ·
  <a href="PRIVACY.md">Privacy</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

# Plebeian

Bring your Plex, Jellyfin, and Emby libraries together on your phone, computer, or TV.
Search across servers, pick up an episode where you left off, or take a playlist offline.

## Using Plebeian

1. Choose **Plex**, **Jellyfin**, or **Emby** on the sign-in screen. For Plex, follow the sign-in link or scan the QR code. For Jellyfin and Emby, choose a nearby server or enter its address.
2. Open **Libraries** to browse your collection. Search looks across the servers connected to your profile. If you have several copies of a title, you can choose which one to play.
3. Use **Continue Watching** to resume playback. On a shared TV, switch profiles to see another viewer’s libraries and progress.

## Report a problem

Open **Settings → Advanced → View Logs**, then choose **Report a problem**.
The startup error screen offers the same action. Review the diagnostics for
personal details. You can copy the text or save a file, then choose
**Open GitHub** to start a report with your app version filled in. Paste or
attach only what you want to share publicly. You can also open the
[bug report form](https://github.com/seanocali/Plebeian/issues/new?template=bug_report.yml) on another device.

## Download

Find Plebeian builds on the [GitHub releases page](https://github.com/seanocali/Plebeian/releases).

| Platform | Download |
| --- | --- |
| Android | [arm64](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-android-arm64-v8a.tar.gz) · [armv7](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-android-armeabi-v7a.tar.gz) · [x86_64](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-android-x86_64.tar.gz) |
| iOS | [Unsigned IPA](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-ios.ipa) |
| Windows | [Installer (x64, arm64)](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-windows-installer.exe) |
| macOS | [DMG (x64, arm64)](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-macos.dmg) |
| Linux x64 | [.deb](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-x64.deb) · [.rpm](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-x64.rpm) · [.pkg.tar.zst](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-x64.pkg.tar.zst) · [.flatpak](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-x64.flatpak) · [.AppImage](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-x64.AppImage) · [portable tar.gz](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-x64.tar.gz) |
| Linux arm64 | [.deb](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-arm64.deb) · [.rpm](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-arm64.rpm) · [.pkg.tar.zst](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-arm64.pkg.tar.zst) · [.flatpak](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-arm64.flatpak) · [.AppImage](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-arm64.AppImage) · [portable tar.gz](https://github.com/seanocali/Plebeian/releases/latest/download/plebeian-linux-arm64.tar.gz) |

<details>
<summary>Install with a package manager</summary>

### Linux — Flatpak

Install Flatpak with your distribution's package manager, download the bundle for your architecture above, then run:

```bash
flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub org.freedesktop.Platform//25.08
flatpak install --user ./plebeian-linux-x64.flatpak
flatpak run io.github.seanocali.plebeian
```

On arm64, install `plebeian-linux-arm64.flatpak`.

<details>
<summary>Sandbox, playback, and folder access</summary>

- Not on Flathub — the remote supplies the Freedesktop runtime only.
- Video playback needs a Wayland session; a pure X11 session shows the interface but cannot create the video plane.
- No host or home filesystem access; app data lives in `~/.var/app/io.github.seanocali.plebeian/`. Add host folders through the desktop file chooser portal, and keep download folders writable.
- Network, display, audio, and device access are enabled. `--device=all` (Flatpak 1.14 compatibility) exposes more than GPUs and controllers; session-bus access stays filtered.

</details>

### Linux — AppImage

Download the AppImage for your architecture above, then run:

```bash
chmod +x plebeian-linux-x64.AppImage
./plebeian-linux-x64.AppImage
```

[Gear Lever](https://flathub.org/apps/it.mijorus.gearlever) and AppImageUpdate update it from the latest release. Without FUSE, add `--appimage-extract-and-run`.

</details>

## Features

### Make the interface your own

Open **Settings → Appearance → Design Language** to choose Material, Cupertino, or Fluent.
With **Auto**, Plebeian uses Cupertino on Apple devices, Fluent on Windows, and Material on Android and Linux.
You can also adjust the number of posters per row and enable **Force TV mode** for a desktop connected to a TV.

### Browse & Discover
- Libraries, collections, and playlists — video and audio
- Shuffle a whole movie or TV library
- Discover hub — Continue Watching, Next Up, trending, and recommendations
- Continue Watching shows a title held in several libraries or on several servers once, and asks which copy to play
- Cross-server search across every connected Plex, Jellyfin, and Emby server, including actors and directors
- Filtering, sorting, and alphabetical jump navigation
- Folder browsing and folder playback — home-video libraries open in folder view
- Resolution, HDR/Dolby Vision, and audio-format badges on cards and detail pages
- Favorites and unwatched library filters[^mb]
- Extras — trailers, deleted scenes, behind-the-scenes

### Explore
- Explore tab — watchlist, trending, popular, and recommendation rows from Plex Discover[^plex]
- Search any connected catalog source
- Catalog titles matched back to your own libraries by external ID
- Watchlist sync — add and remove titles on your Plex watchlist from anywhere in the app

### Playback
- Wide codec support (HEVC, AV1, VP9, and more)
- HDR and Dolby Vision[^hdr]
- Direct play, or transcode presets from 240p/320 kbps to 1080p/20 Mbps
- Multi-version switching with per-version file details
- Full ASS/SSA subtitles with customizable styling
- Online subtitle search & download[^plex]
- Audio & subtitle choices remembered per title, or follow the server's per-episode selections
- Progress sync and resume
- Auto-play next episode with skip intro / skip credits
- Chapter navigation with thumbnail scrub previews
- Playback speed from 0.25x to 8x, audio sync offset, sleep timer (fixed durations or end of video)
- Video zoom 50-200% with pinch, presets, and hotkeys
- Audio passthrough[^pass], output channel limit (5.1 or stereo, with center-channel boost), and loudness normalization
- File Info sheet — every version, file, and stream the server reports
- Ambient lighting and GLSL shader presets[^mpv]
- Picture-in-Picture[^pip]
- Refresh-rate matching[^rrm]
- External player launch (VLC, MX Player, etc.) with progress sync back[^android]

### Music
- Music libraries — artist, album, and track browsing with square artwork
- Album and artist screens with play, shuffle, and Instant Mix
- Gapless playback with a full play queue — reorder, remove, play next, add to queue
- Now Playing with synced lyrics[^lyrics], persistent mini-player, and sleep timer
- Background playback with lock-screen, media-key, and notification controls[^bgaudio]
- Offline playback of downloaded albums and tracks
- Streaming quality presets — Original, 320, 192, or 128 kbps

### Live TV & DVR
- Live TV channel browsing, tuning, and favorites
- EPG guide with What's On and per-show schedules
- DVR recording rules, scheduled recordings, and a rememberable recording target library[^plex]
- Multi-server Live TV support where available

### Downloads & Offline
- Download movies, shows, and music for offline playback[^dl]
- Background queue with pause / resume
- Sync rules for automatic downloads, with per-show "Include Specials"
- Offline browsing with watch state sync-back on reconnect

### Integrations
- Discord Rich Presence in desktop builds configured with a Discord application ID
- Plebeian Remote — control desktop and TV from mobile
- Watch Next row and tvOS Top Shelf[^shelf]
- [`plebeian://` links](#plebeian-links) to open a profile, play a title, or tune a channel from Home Assistant, launchers, or an NFC tag; any movie, show, or episode menu shows its link[^links]

### Profiles and controls
- Desktop, mobile, and TV — full D-pad, keyboard, and gamepad support
- Multiple servers at once — Plex, Jellyfin, and Emby side by side
- Profiles with per-profile downloads, watch state, and settings; Plex Home switching with PIN
- Jellyfin and Emby local-server discovery and multiple URLs per server; Quick Connect sign-in[^jf]
- TV layout options — corner spotlight backdrop, full-card artwork, and Force TV mode on desktop
- Customizable keyboard shortcuts[^desktop]
- Metadata and artwork editing
- Settings import/export
- Localized in English plus 21 translations

[^jf]: Jellyfin only.
[^mb]: Jellyfin and Emby only.
[^plex]: Plex only.
[^hdr]: In-app HDR toggle on Windows, macOS, iOS, tvOS, and Linux — Linux needs a colour-managed Wayland compositor. Dolby Vision on Android, macOS, and Apple TV.
[^pass]: Desktop, Android TV, and Apple TV.
[^mpv]: Requires the mpv player backend — Android defaults to ExoPlayer. Not applied to Dolby Vision on Apple platforms.
[^pip]: Android, iOS, and macOS — not on Android TV or Apple TV.
[^rrm]: Windows, Android, and tvOS.
[^android]: Progress sync on Android.
[^lyrics]: Where your server provides lyrics.
[^bgaudio]: tvOS pauses music when the app is backgrounded.
[^dl]: Not available on tvOS.
[^desktop]: Desktop only.
[^shelf]: Android TV / Fire TV and tvOS.
[^links]: Android, iOS, macOS, and tvOS.

## Plebeian links

Links start Plebeian from outside the app. Any link may add `profile=<profile>`: a profile id, a Plex Home user UUID, or a display name (ignoring case; it must match one profile). Plebeian switches to that profile first, and a protected profile still asks for its PIN. A link replaces whatever is playing.

| Link | Does |
|---|---|
| `plebeian://open` | Opens Plebeian |
| `plebeian://play?server=<server>&id=<item>` | Plays one item on one server, any backend |
| `plebeian://play?type=movie\|show&tmdb=<n>` | Plays a title from whichever server has it. Use `tmdb`, `tvdb`, `imdb=tt<n>`, or `plex=<hash>` (the Plex GUID without `plex://movie/`) |
| `plebeian://live?channel=<channel>` | Tunes a Live TV channel by key, number, or call sign. Optional `server=<server>` and `start=beginning\|live` |

For a show, `mode=next` (the default) plays the next episode to watch, and `mode=shuffle` plays the show shuffled. The menu of any movie, show, or episode has **Show link**, and each profile's menu in **Switch Profile** has **Show profile link**. Both show the link as text and a QR code.

```sh
# Android / Android TV, over adb (Home Assistant: remote.turn_on with activity: plebeian://...)
adb shell am start -a android.intent.action.VIEW -d "plebeian://play?type=show\&tvdb=81189\&profile=Kids"
# macOS
open "plebeian://play?type=movie&tmdb=603"
```

On iOS, use the Open URLs action in Shortcuts.

## Building from Source

### Prerequisites
- Flutter SDK 3.50.3 for development and release builds.
  Windows uses the stock Flutter engine and the `media_kit_hdr` surface.
  The surface attaches to Plebeian's existing libmpv session and bundled DLL,
  so the separate media_kit Windows libmpv bundle is not installed.
- Apple TV uses the published [FlutterTV engine](https://github.com/fluttertv/flutter-tvos/releases/tag/v3.50.2-tvos.1.13.2). On a Mac with Xcode, use Flutter 3.50.2 from `tvos/engine.version`, then run `flutter pub get --enforce-lockfile --no-example`, `tvos/scripts/fetch_engine.sh`, and `tvos/scripts/pod_install.sh` before opening `tvos/Runner.xcworkspace`.
- A Plex account, or a Jellyfin or Emby server with user credentials

### Setup

```bash
git clone https://github.com/seanocali/Plebeian.git
cd Plebeian
flutter pub get
scripts/codegen.sh
flutter run
```

<details>
<summary>Code generation</summary>

After modifying model classes or other generated sources:

```bash
scripts/codegen.sh
```

After modifying translations:

```bash
dart run slang
```

</details>

<details>
<summary>Packaging a Flatpak bundle</summary>

Packages an **already fully resolved Linux release bundle** — pinned libmpv and bundled libraries included, not a Flathub source-build manifest. Run it on Linux, on the same architecture as the bundle, after following the bundle preparation steps in [the Linux release workflow](.github/workflows/build.yml): `flutter build linux` alone does not produce all the required bundled libraries.

Install the packaging tools (Debian/Ubuntu shown) plus the native-architecture SDK and runtime:

```bash
sudo apt-get update
sudo apt-get install -y flatpak flatpak-builder imagemagick
flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub org.freedesktop.Platform//25.08 org.freedesktop.Sdk//25.08

BUNDLE_DIR=build/linux/x64/release/bundle
python3 linux/packaging/build-flatpak.py --bundle "$BUNDLE_DIR" --arch x64 --output "$PWD"
```

That writes `plebeian-linux-x64.flatpak`, installable with the Flatpak commands above; on arm64, use the prepared arm64 bundle directory and `--arch arm64`. Package from the checkout matching the bundle, since the version comes from `pubspec.yaml`.

Cross-architecture packaging needs native Flatpak tools, a registered binfmt interpreter, and the target SDK/runtime installed with `flatpak install --user --arch=x86_64` (or `aarch64`) — never run Flatpak's namespace tools under emulation. Pass `--arch x64` or `--arch arm64` to the checker and the matching Flatpak architecture to `flatpak run --arch=...`.

Check the installed package against the runtime (not just the SDK), then launch it on a Wayland desktop and exercise streaming, audio, downloads/offline playback, and file chooser portals:

```bash
python3 linux/packaging/check-flatpak.py
```

The check fails on a non-executable entry point or an unresolved bundled ELF dependency. A container without a GPU can use `flatpak run --env=GALLIUM_DRIVER=softpipe io.github.seanocali.plebeian` for software-rendered verification; this is not a hardware-decoding or HDR test.

</details>

<details>
<summary>Local checks</summary>

```bash
scripts/ci_checks.sh
```

To install the same pre-commit checks locally:

```bash
scripts/setup_hooks.sh
```

End-to-end tests (Android emulator plus a Dockerized Jellyfin fixture):

```bash
python3 scripts/maestro/run_maestro.py basic
```

</details>

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for development workflow, formatting, tests, and translation guidelines.

## License and attribution

Plebeian is a modified version of [Plezy](https://github.com/edde746/plezy) by edde746.
Both projects use the [GNU General Public License v3.0](LICENSE). You can also read the
license in **Settings → About → Open Source Licenses → Plebeian**.

## Acknowledgments

- Built with [Flutter](https://flutter.dev)
- Supports [Plex Media Server](https://www.plex.tv), [Jellyfin](https://jellyfin.org), and [Emby](https://emby.media)
- Playback powered by [mpv](https://mpv.io) via the [mpv-build](https://github.com/edde746/mpv-build) pipeline (started as a fork of [MPVKit](https://github.com/mpvkit/MPVKit); on Android through its mpv-android library, whose Kotlin/JNI glue descends from [libmpv-android](https://github.com/jarnedemeulemeester/libmpv-android)), Android [ExoPlayer](https://developer.android.com/media/media3/exoplayer), and [libass-android](https://github.com/peerless2012/libass-android)
