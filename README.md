# Delfan

Standalone multi-platform streaming client for Delfan (**Linux Desktop + Windows Desktop + Android Phone**), built with **Flutter (`3.38.5`)** and **`media_kit` (`libmpv`)**, with optional **External Player (`VLC`, `mpv`, custom binary)** launching and automated **Linux AppImage/`.deb`/`.tar.gz`**, **Windows x64 portable `.zip`**, and **Android `.apk`** releases.

## Features

- **Full Streaming Browser UI:**
  - **Home (`Vitrin`):** Featured banner, **Continue Watching** shelf with resume progress bars, horizontal media carousels (`vige`, `updated_serie`, `NewMovie`, `NewSerie`, `Nostalgy`, `Collection`), and quick genre filters.
  - **Movies & Series Catalogs:** Origin filters (`All`, `Foreign`, `Iranian`), audio/subtitle filters (`All`, `Dubbed`, `Subtitled`, `Original`), and infinite-scroll / paginated poster grids.
  - **Search & Advanced Filters:** Search by title/actor with media type, audio/subtitle track, genre, country, year range, minimum IMDb score, sort order, series status, and exact-title filters.
  - **Favorites:** Segmented Movie / Series tabs with paginated loading, optimistic favorite toggling, and full rollback on network failure.
  - **Details & Episode Picker:** Poster display, IMDb/year/genre/country metadata, Cast & Crew strip, default-player CTA (`Built-in` or `VLC` on Android; `Built-in`, `VLC`, `mpv`, or custom executable on Linux & Windows), season tabs (bounds-clamped), quality/episode rows with `[VIP]`, `[Disabled]`, and `[Watched]` badges, merged subtitle selector, trailer playback, and related titles.
- **Built-in & External Playback:**
  - **Embedded `media_kit` (`libmpv`) Player:** Hardware-accelerated playback on Linux desktop, Windows desktop, and Android phones, automatic redirect resolution for `play.php` mirror links, automatic embedded MKV soft-subtitle + external `.srt`/`.vtt`/`.ass` subtitle switching (`C` shortcut on desktop & subtitle menu) with RTL-aware `Vazirmatn` rendering, audio track selector, playback speed (`0.75x`–`2.0x`), desktop keyboard shortcuts (`Space`, `←`/`→`, `↑`/`↓`, `M`, `F`, `C`, `Esc`), mobile touch gestures (tap to toggle OSD, double-tap left/right to seek ±10s) and auto-landscape playback, native GTK fullscreen on Linux and Win32 fullscreen on Windows, immediate `[Watched]` marking when playback starts, and automatic 10-second + pause/exit resume position saving (with trailer isolation so trailers never overwrite episode progress).
  - **External Player Launcher (Linux, Windows & Android VLC):** Launch streams directly in **VLC** on Linux, Windows, and Android (`org.videolan.vlc` intent with `FileProvider` external `.srt` subtitle sharing), or in **external `mpv`** / a **custom executable** on Linux and Windows desktop.
- **Bilingual RTL / LTR Interface:** Instant live switch between **Persian (`فارسی`, RTL, `Vazirmatn`)** and **English (`LTR`, `Inter`)**, plus server-side catalog title language switching (`Fa` / `EN`).
- **Session & Config Compatibility:**
  - Atomic `0600` config persistence (`~/.config/delfan-linux/config.json` inside a `0700` directory on Linux, and app-private storage via `path_provider` on Windows & Android) compatible with existing `android_id`, `user_name`, `token`, and `base_url` sessions.
  - Automatic mirror fallback (`base_url` -> default mirror -> GitHub fallback list), `forse` (`TT`/`TF`) handling, serialized rotating-token queue (`q1`, `q2`, `an`, `s_n`), and VPN/proxy block banner (`allow != "T"`) with one-click retry.
  - Watch progress and watched episode IDs persisted in `~/.config/delfan-linux/history.json` on Linux (and app-private storage on Windows & Android).

---

## Installing on Android Phones

Pre-built Android `.apk` packages are published on [GitHub Releases](https://github.com/AlirezaDelkhahi/delfan-linux/releases). Download the APK matching your phone's CPU architecture:

- **`delfan-<version>-android-arm64-v8a.apk`** — Recommended for most modern Android phones (64-bit ARM).
- **`delfan-<version>-android-armeabi-v7a.apk`** — For older 32-bit ARM phones.
- **`delfan-<version>-android-universal.apk`** — Universal APK containing all ABIs if you are unsure which architecture your phone uses.

After downloading, open the `.apk` file on your phone and allow **Install unknown apps** for your browser or file manager if prompted.

### Mobile Playback Notes

- **Touch Gestures:** Tap the video surface to toggle on-screen controls (`OSD`), double-tap the left or right half to seek `-10s` / `+10s`, and adjust subtitles, audio tracks, or playback speed directly from the player overlay.
- **Optional External VLC:** Install **VLC for Android** (`org.videolan.vlc`) to launch streams with external subtitles directly from Details or set VLC as your default player in Settings.
- **Auto-Landscape Playback:** Entering the video player switches smoothly to landscape orientation for full-screen viewing and restores your previous orientation when leaving playback.

---

## Installing on Linux (End Users)

Pre-built x86_64 binaries compiled on **Ubuntu 22.04 LTS (`glibc 2.35`)** are published on [GitHub Releases](https://github.com/AlirezaDelkhahi/delfan-linux/releases) for both Ubuntu/Debian and Arch-based distributions:

### Ubuntu / Debian / Linux Mint (`.deb`)

```bash
sudo apt install ./delfan-linux_<version>_amd64.deb
```

Using `apt install ./` automatically resolves host GTK/OpenGL libraries, installs a desktop launcher (`Delfan`), and links `/usr/bin/delfan-linux`. *(Optional: install `vlc` or `mpv` to use external player mode.)*

### Arch Linux / Manjaro / EndeavourOS (`PKGBUILD`)

Download `PKGBUILD` from the GitHub Release assets and build/install locally:

```bash
mkdir -p delfan-linux-pkg && cd delfan-linux-pkg
curl -fsSL -O https://github.com/AlirezaDelkhahi/delfan-linux/releases/latest/download/PKGBUILD
makepkg -si
```

*(If published to the AUR as `delfan-linux-bin`, users can install directly with `yay -S delfan-linux-bin` or `pamac build delfan-linux-bin`.)*

### Universal Single-File AppImage (Any Distro)

```bash
chmod +x Delfan-Linux-x86_64.AppImage
./Delfan-Linux-x86_64.AppImage
```

> **Ubuntu 22.04 / 24.04 tip:** Ubuntu does not pre-install FUSE 2. Either install `libfuse2t64` (Ubuntu 24.04) / `libfuse2` (Ubuntu 22.04), run with `--appimage-extract-and-run`, or install the native `.deb` package above.

---

## Requirements (Host Build & Run)

- **Flutter SDK:** `3.38.5` (via `fvm`, pinned in [`.fvmrc`](.fvmrc))
- **Linux Desktop Packages:**
  - **Manjaro / Arch Linux:**
    ```bash
    sudo pacman -S clang cmake ninja pkgconf gtk3 mpv vlc
    ```
  - **Ubuntu / Debian:**
    ```bash
    sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev mpv vlc
    ```
- **Android Builds (Optional):** Android SDK + JDK 17 configured in your local Flutter environment (`flutter doctor`).

---

## Build, Run & Test (Native Host)

```bash
# Install Dart/Flutter packages
fvm flutter pub get

# Static analysis & unit/widget test suite
fvm flutter analyze
fvm flutter test --reporter expanded

# Run in desktop debug mode
fvm flutter run -d linux

# Build native Linux release bundle
fvm flutter build linux --release
./build/linux/x64/release/bundle/delfan_linux

# Build Android release APKs (when Android SDK is configured)
fvm flutter build apk --release --split-per-abi
```

To test offline or while a VPN is active, run against the local mock Delfan API server:

```bash
python3 docker/mock_api/server.py &
DELFAN_BASE_URL=http://127.0.0.1:8080 ./build/linux/x64/release/bundle/delfan_linux
```

---

## Docker, Cross-Distro Builds & Automated Releases

[`docker-compose.yml`](docker-compose.yml) builds inside **Ubuntu 22.04 LTS (`glibc 2.35`)** so compiled binaries, AppImages, `.deb` packages, and tarballs run across Ubuntu 22.04/24.04, Debian, Mint, Fedora, and Manjaro/Arch:

```bash
# 1. Run analyzer and all unit/widget tests inside Ubuntu 22.04 container
docker compose run --rm test

# 2. Build Ubuntu 22.04-compatible Linux release bundle into ./dist/
docker compose --profile build run --rm build

# 3. Package portable AppImage, Ubuntu/Debian .deb, or .tar.gz into ./dist/
docker compose --profile package run --rm appimage
docker compose --profile package run --rm deb
docker compose --profile package run --rm tarball

# 4. Start offline mock Delfan API server on 127.0.0.1:8080
docker compose --profile dev up -d mock-api

# 5. Optional containerized GUI execution (forwards X11/Wayland, /dev/dri, audio, and ~/.config/delfan-linux)
docker compose --profile gui up app
```

### Automated GitHub Releases

[`.github/workflows/release.yml`](.github/workflows/release.yml) runs parallel Linux (`ubuntu-22.04`), Windows (`windows-latest`), and Android (`ubuntu-24.04`) build jobs and publishes a unified release on every `v*` tag push (or `workflow_dispatch`):

- **Linux Assets:** `Delfan-Linux-x86_64.AppImage`, `delfan-linux_<version>_amd64.deb`, `delfan-linux-<version>-linux-x64.tar.gz`, and checksum-pinned `PKGBUILD`
- **Windows Asset:** `delfan-<version>-windows-x64.zip` (portable bundle containing `delfan.exe`, `libmpv-2.dll`, and ANGLE runtime DLLs)
- **Android Assets:** `delfan-<version>-android-arm64-v8a.apk`, `delfan-<version>-android-armeabi-v7a.apk`, and `delfan-<version>-android-universal.apk`
- **Checksums:** Unified `SHA256SUMS.txt` covering all Linux, Windows, and Android binary release assets

```bash
git tag v1.0.0
git push origin v1.0.0
```

#### Optional Android Release Signing Secrets

To sign CI-built APKs with your release keystore, configure all four GitHub repository secrets:

- `ANDROID_KEYSTORE_BASE64` — Base64-encoded `.jks` / `.keystore` file
- `ANDROID_KEYSTORE_PASSWORD` — Keystore password
- `ANDROID_KEY_ALIAS` — Signing key alias
- `ANDROID_KEY_PASSWORD` — Key password

When any of these secrets are unset, the workflow falls back to debug signing so CI APK builds still succeed for testing.

#### Optional Telegram Release Notifications

To receive release notifications (with the `arm64-v8a` APK uploaded directly when ≤ 49 MiB, or a release/run link fallback) and build-failure alerts in Telegram, create a bot via `@BotFather` and configure these two GitHub repository secrets:

- `TELEGRAM_BOT_TOKEN` — Bot token from `@BotFather`
- `TELEGRAM_CHAT_ID` — Target chat ID, numeric user ID, or channel ID/handle (`@channelname` or `-100...`)

When either secret is unset, the Telegram steps skip cleanly. The Android job also wraps APK builds in a 2-attempt retry to ride out transient Maven Central `429` rate limits and configures Gradle caching via `gradle/actions/setup-gradle@v4` (note: GitHub caches saved on tag refs are not shared across tags—run the workflow once via `workflow_dispatch` on `main` to warm a shared cache).

---

## Repository Structure

```text
.
├── pubspec.yaml                                    # Flutter dependencies & bundled Vazirmatn/Inter fonts
├── android/                                        # Android Gradle config, manifest, and launcher resources
├── linux/                                          # GTK3 Linux runner, CMake, LC_NUMERIC=C & fullscreen channel
├── windows/                                        # Win32 Windows runner, icon, CMake & fullscreen channel
├── lib/
│   ├── main.dart                                   # MediaKit initialization & dependency injection
│   ├── app.dart                                    # Theme, locale, and RTL/LTR Directionality
│   ├── core/
│   │   ├── api/                                    # DelfanApiInterface, DelfanClient, protocol.dart, models
│   │   ├── player/                                 # ExternalPlayerInterface & ExternalPlayerLauncher (VLC/mpv)
│   │   ├── storage/                                # Atomic 0600 FileConfigStore & FileHistoryStore
│   │   ├── l10n/                                   # Bilateral FA/EN strings
│   │   └── theme/                                  # Cinema dark theme tokens
│   └── features/
│       ├── shell/                                  # AppStateController, AppShell, MediaPosterCard
│       ├── home/                                   # Vitrin hero, Continue Watching, horizontal shelves
│       ├── catalog/                                # Movies & Series filterable grids
│       ├── search/                                 # Search & collapsible Advanced Filters
│       ├── favorites/                              # Movie/Series favorites tabs
│       ├── details/                                # Details, season/quality/subtitle picker, external launch
│       ├── player/                                 # Embedded media_kit libmpv player & OSD controls
│       ├── auth/                                   # 11-digit phone + password login dialog
│       └── settings/                               # Account, language, default player, mirror diagnostics
├── test/
│   ├── core/                                       # Protocol, config store, history store, client, external player tests
│   └── features/                                   # Season clamping, player resume/trailer, RTL/LTR widget tests
├── docker/
│   ├── Dockerfile.build                            # Ubuntu 22.04 LTS Flutter 3.38.5 + appimagetool builder
│   ├── Dockerfile.gui                              # Multi-stage slim Ubuntu runtime container
│   ├── Dockerfile.mock-api                         # Python 3.12-slim mock server container
│   └── mock_api/server.py                          # Stateful mock Delfan API server (all 11 actions)
├── .github/workflows/
│   └── release.yml                                 # Multi-platform CI release workflow (Linux, Windows & Android)
├── packaging/
│   ├── lib-bundle.sh                               # Shared runtime library bundler & wrapper generator
│   ├── build-appimage.sh                           # Portable x86_64 AppImage packager
│   ├── build-deb.sh                                # Ubuntu/Debian amd64 .deb packager
│   ├── build-tarball.sh                            # Portable Linux x86_64 .tar.gz packager
│   ├── PKGBUILD                                    # Arch / Manjaro AUR delfan-linux-bin recipe
│   ├── delfan-linux.svg                            # Vector application icon
│   └── delfan-linux.desktop                        # FreeDesktop launcher entry
├── docker-compose.yml                              # Multi-service Compose orchestration
└── PLAN.md                                         # Architecture & protocol implementation specification
```
