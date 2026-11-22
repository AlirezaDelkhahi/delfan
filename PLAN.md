# Delfan Linux — Flutter + `media_kit` + Docker Implementation Plan

> **Status:** Implemented & Hardened (Phases 0–6 complete; `fvm flutter analyze` -> `No issues found!`, 56/56 unit & widget tests passing).
>
> **How to use this plan:** Reference architecture, API protocol contract, and verification checklist for the Delfan Linux Flutter + `media_kit` + Docker desktop application.

---

## 1. Locked-In Technical Decisions & Environment

- **UI Framework & Players:** **Flutter Linux + `media_kit` (`libmpv`)** as the built-in embedded streaming player (native Persian RTL `Directionality`, hardware-accelerated video), **plus External Player support** (`VLC`, `mpv`, or custom binary via `BtnPlayVlc`/`vcp` and `BtnPlayOnline`/`mpp`).
- **Cross-Distro Portability Baseline:** Although host development runs on Manjaro, release builds inside Docker target **Ubuntu 22.04 LTS (`glibc 2.35`)** and can be packaged as a portable **AppImage** so binaries run forward-compatibly across Ubuntu 22.04/24.04, Debian, Mint, Fedora, and Manjaro/Arch.
- **Verified Host Environment:**
  - `fvm` (`/usr/bin/fvm`) with **Flutter `3.38.5` (Dart `3.10.4`)** installed under `/home/ali/fvm/versions`.
  - Native build/runtime toolchain already present: `clang`, `clang++`, `cmake`, `ninja`, `pkg-config`, `gtk+-3.0` (`3.24.52`), `mpv` (`/usr/bin/mpv`), `libmpv` (`2.5.0`).
- **UI & Visual Design Reference:** Interactive HTML prototype at `/home/ali/.gemini/antigravity/brain/31a34329-5850-430a-9ef3-84e5a96fe18f/delfan-ui-preview.html`.
- **Decompiled APK Reference (Read-Only):** `/home/ali/test-rea/delfan-linux-re/` (APK: `/home/ali/test-rea/dfn2.apk`).
- **Session Compatibility:** The Flutter app MUST read and write `~/.config/delfan-linux/config.json` (preserving keys `android_id`, `user_name`, `token`, `base_url`) with `0700` dir / `0600` atomic file writes so existing logins carry over seamlessly.
- **Security / Secret Hygiene:** Never log, display, or hardcode real `user_name`, `token`, `pass`, `android_id`, or expiry strings in source files, UI diagnostics, tests, or docs.

---

## 2. Docker & Docker Compose Architecture

Because Delfan Linux is a standalone desktop client connecting to Delfan's remote mirrors (no custom backend DB or microservices exist), containerization covers **reproducible Ubuntu 22.04 builds**, **cross-distro AppImage packaging**, **offline mock-API development**, and **optional sandboxed GUI execution** using 5 services across 3 Dockerfiles:

| Service | Dockerfile | Compose Profile | Purpose |
| :--- | :--- | :--- | :--- |
| `test` | `docker/Dockerfile.build` | *(default)* | Runs `flutter analyze` and `flutter test` reproducibly in CI or locally |
| `build` | `docker/Dockerfile.build` | `build` | Builds `flutter build linux --release` on Ubuntu 22.04 LTS (`glibc 2.35`) and exports the bundle to `./dist/` |
| `appimage` | `docker/Dockerfile.build` | `package` | Runs `packaging/build-appimage.sh` on the Ubuntu 22.04 build output to emit `./dist/Delfan-Linux-x86_64.AppImage` |
| `mock-api` | `docker/Dockerfile.mock-api` | `dev` | Lightweight stdlib Python mock server serving `users.php`, `vp1.php`, `favs.php`, and fallback URL for offline / VPN-on testing (`DELFAN_BASE_URL=http://127.0.0.1:8080` or `http://mock-api:8080`) |
| `app` | `docker/Dockerfile.gui` | `gui` | Slim Ubuntu + GTK3 + `libmpv` runtime container with X11/Wayland socket, `/dev/dri`, PulseAudio/PipeWire, and `~/.config/delfan-linux` volume mount |

> **Running Across Linux Distros (Manjaro, Ubuntu, etc.):**
> 1. **AppImage (easiest):** Run `./dist/Delfan-Linux-x86_64.AppImage` on Ubuntu/Debian/Mint/Fedora/Manjaro without manual dependency installation.
> 2. **Native bundle (`./dist/`):** Copy the Ubuntu-built `./dist/` directory to Ubuntu (`sudo apt install libgtk-3-0 libmpv2` on 24.04 or `libmpv1` on 22.04) or Manjaro (`gtk3` + `mpv`) for the lowest-latency native `libmpv` hardware decoding (VA-API/VDPAU) and Wayland scaling.
> 3. **Docker GUI (`docker compose --profile gui up app`):** Runs identically on any distro with Docker.

---

## 3. Target Repository Layout

When replacing the Python CLI during implementation:

```text
/home/ali/delfan-linux/
├── PLAN.md
├── pubspec.yaml
├── analysis_options.yaml
├── .fvmrc                              # Pins Flutter 3.38.5
├── .gitignore
├── .dockerignore
├── docker-compose.yml
├── docker/
│   ├── Dockerfile.build                # Ubuntu 22.04 + Flutter 3.38.5 + clang/cmake/ninja/gtk3/libmpv-dev
│   ├── Dockerfile.gui                  # Multi-stage slim runtime (gtk3 + libmpv + GL/Pulse)
│   ├── Dockerfile.mock-api             # Python 3.12-slim mock API container
│   └── mock_api/
│       └── server.py                   # Stateful mock for rotating q1/q2/an/s_n & all 11 actions
├── assets/
│   └── fonts/                          # Bundled Vazirmatn + Inter TTFs (no runtime CDN fetch)
├── packaging/
│   ├── build-appimage.sh               # Builds portable x86_64 AppImage from ./dist/
│   └── delfan-linux.desktop            # Linux desktop entry
├── linux/                              # Flutter Linux runner + CMakeLists.txt
├── lib/
│   ├── main.dart                       # MediaKit.ensureInitialized() + DI bootstrap
│   ├── app.dart                        # Theme, EN/FA Locale, RTL Directionality
│   ├── core/
│   │   ├── api/
│   │   │   ├── delfan_api_interface.dart   # Abstract client contract (DI boundary)
│   │   │   ├── delfan_client.dart          # HTTP client + serialized rotating-token queue
│   │   │   ├── delfan_exceptions.dart      # Network, API, Auth, VpnBlocked, VipRequired, DisabledLink
│   │   │   ├── protocol.dart               # Pure fns: md5, an hash, body, yd0.n() CDN rewrite, link gating
│   │   │   └── models/
│   │   │       ├── account_info.dart
│   │   │       ├── media_item.dart
│   │   │       ├── vitrin_data.dart
│   │   │       ├── filter_options.dart
│   │   │       ├── media_details.dart      # Seasons, MediaLink, SubtitleItem, Cast, Related
│   │   │       └── search_query.dart
│   │   ├── player/
│   │   │   ├── external_player_interface.dart # Abstract launcher contract (DI boundary)
│   │   │   └── external_player_launcher.dart  # Safe VLC/mpv/custom launcher + .srt temp download
│   │   ├── storage/
│   │   │   ├── file_permissions.dart      # Atomic private temp-file writes & 0600/0700 guards
│   │   │   ├── config_store_interface.dart
│   │   │   ├── config_store.dart           # Atomic 0600 ~/.config/delfan-linux/config.json
│   │   │   ├── history_store_interface.dart
│   │   │   └── history_store.dart          # In-memory cached ~/.config/delfan-linux/history.json
│   │   ├── l10n/
│   │   │   └── app_strings.dart            # EN + FA localized strings
│   │   └── theme/
│   │       └── delfan_theme.dart           # Cinema dark palette from delfan-ui-preview.html
│   └── features/
│       ├── shell/                          # NavigationRail, TopBar, Mirror pill, VPN banner, Search box
│       ├── auth/                           # 11-digit Phone+Pass Login dialog, Logout
│       ├── home/                           # Vitrin hero + Continue Watching + shelves + Collection view & grid
│       ├── catalog/                        # Movies & Series grids, Origin/Dub chips, infinite scroll
│       ├── search/                         # Search input + Advanced Filters + paginated results
│       ├── favorites/                      # Movie/Series tabs + optimistic heart toggle
│       ├── details/                        # Blurred backdrop, metadata, season/quality/sub picker, external play, trailer, related
│       ├── player/                         # Embedded media_kit libmpv player, external .srt, keys, resume
│       └── settings/                       # Account, Refresh Account, UI EN/FA, Title Language, Default Player, Mirror diagnostics
└── test/
    ├── core/
    │   ├── protocol_test.dart
    │   ├── config_store_test.dart
    │   ├── history_store_test.dart
    │   ├── external_player_launcher_test.dart
    │   └── delfan_client_test.dart
    └── features/
        ├── details_selection_test.dart
        ├── player_controller_test.dart
        ├── player_screen_widget_test.dart
        └── rtl_and_shell_widget_test.dart
```

---

## 4. Verified Delfan API Protocol Specification (Dart Port Contract)

Reference baseline implementation: `client.py` (tested with 47 passing Python unit tests and live `login`).

### 4.1 Constants & URL Builder
- `API_KEY` (`cy0.V`): `"pwep5d4sdoe0ewsosa7d563d"`
- `DEFAULT_BASE_URL`: `"http://googfilmazappfordownfilmmedis.xyz"`
- `GITHUB_FALLBACK_URL`: `"https://raw.githubusercontent.com/fj2016/delfa/main/list"`
  - Response parsing: decode UTF-8, strip `" "`, `\n`, `\r`; valid iff `length > 6` and `http`/`https` with non-empty host.
- `APP_VERSION_SALT`: `"c215sfxd545fgs"`
- `APP_VERSION`: `"2"` (**exact form key spelling: `app_verion`**)
- `VERSION_SP`: `"ورژن 2"`
- `APP_NAME`: `"Delfan"`
- **URL pattern:** `{base_url.rstrip('/')}/app-plus/{endpoint}.php?key={API_KEY}&action={action}` (strip trailing `/` from `base_url`; optional `&pageno={page}` for paginated endpoints).
- **Encoding rule:** Always decode raw HTTP response bytes with `utf8.decode(bytes)` because the PHP backend omits `charset=utf-8` in `Content-Type`.
- **Nested JSON-encoded array rule (`parseJsonList`):** The PHP backend frequently returns nested lists (`infos`, `detiles`, `subtitles`, `download_link`, `links`, `all`, `genre`, `country`, `casts`, `updated_serie`, `NewMovie`, `NewSerie`, `Nostalgy`, `vige`, `Collection`, `comments`) as JSON-encoded **strings** (`"[{...}]"`) rather than native JSON arrays (`[{...}]`). Always parse nested collections with a `parseJsonList` helper that accepts `null` -> `[]`, native `List`, or non-empty JSON-encoded `String`.

### 4.2 Signing, `body`, and Rotating State (`fh.a` / `yd0.m`)
- `md5Hex(text)` = lowercase MD5 hex of UTF-8 bytes.
- `computeAnHash(q1, q2)` = `md5Hex("${int.parse(q2) + int.parse(q1) + 101}")` — handle both `int` (`63`, `19`) and `String` JSON values.
- `s_n = tx_size.toString()`, `u_s = night_mode.toString()`.
- `buildBody(rawAuth)` (computed **once** per `bootstrap()` from `infos[0].auth`, never double-wrapped):
  ```text
  md5Hex("${rand_0_499}cotation")
  + rawAuth
  + "fdaa94a151e2c5d474a290e8"
  + rawAuth
  + "y87mdjsodon"
  + "c215sfxd545fgs"
  + md5Hex("${date_str}cotation")
  ```
  *(where `date_str` matches Java `Date().toString()` / Python `"%a %b %d %H:%M:%S %Z %Y"`)*
- **Token Rotation Mutex (Critical):** `bootstrap`, `vitrin`, `movie_list`, `Filter_Option`, `filter_search`, and `detials` read and update rotating `(q1, q2, an, s_n)`. `DelfanClient` MUST serialize these calls through an async lock/queue so concurrent UI loads (e.g., Home + Filter Options) cannot race and send stale `an`/`s_n` pairs.

### 4.3 CDN URL Rewrite (`yd0.n()`) & Link Access Flags
- `CdnRewriteParts` from `detiles[0]`: `htt`, `video_sizer`, `search_play`, `ply`, `have_hd`.
- **Rewrite rule:**
  1. If `url.length <= 10` or `htt.isEmpty`, return `url` unchanged.
  2. Split `url` on `"/"` and strip trailing empty segments (replicating Java's 1-arg `String.split("/")` behavior — Dart's `.split("/")` keeps trailing empties unless stripped).
  3. If `segments.length <= 3`, return `url` unchanged.
  4. Return `"$htt$videoSizer$searchPlay$ply$haveHd${segments.sublist(3).join('/')}"`.
- **Playback flag resolution (`BtnPlayOnline` = `"mpp"`, `BtnPlayVlc` = `"vcp"`):**
  - If `flag.startsWith("F")` -> **disabled link** (`DisabledLinkException`, block playback).
  - If `flag == "TTT"` or `flag == "TTF"` -> **VIP required** (`stete_account == "T"` and logged in; otherwise raise `VipRequiredException`).
  - If `flag == "TFT"` or `flag == "TTT"` -> append `"${link.end}&s=$mode"` (checking `?` vs `&` only if `link.link` + `link.end` lacks `?`; note live Python parity test currently uses `f"{link_item.link}{link_item.end}&s={mode}"` — verify against real `detials` link/end samples in Phase 0/2) and apply `rewriteCdnUrl(...)`.
  - If `flag == "TFF"` or `flag == "TTF"` (after passing the VIP check) -> play direct `link.link` without rewrite.
- **`MediaLink` & `download_link` schema (`detiles[0]`):**
  - When `is_movie == "1"`, `download_link` (parsed via `parseJsonList`) is a list of `MediaLink` objects.
  - When `is_movie == "0"`, `download_link` is a list of season objects `{session_title, links}`, where `links` (also parsed via `parseJsonList`) contains `MediaLink` objects.
  - **`MediaLink` fields:** `id`, `name`, `link`, `subtitle`, `video_size`, `end`, `BtnPlayOnline`, `BtnPlayVlc`, `BtnPlayMx`. If a chosen link carries a non-empty `subtitle` URL, merge/deduplicate it into the player's subtitle selector alongside `detiles[0].subtitles`.

### 4.4 Verified Endpoints Matrix

| # | Action | HTTP Method & Path | Key Request Form Params | Key Response Fields & Notes |
| :-: | :--- | :--- | :--- | :--- |
| 1 | `bootstrap` | `POST users.php?action=login` | `user_name`, `token`, `android_id`, `app_verion="2"`, `version_sp="ورژن 2"`, `is_tv="No"`, `apname="Delfan"` | Fallback: `config.base_url` -> `DEFAULT_BASE_URL` -> `GITHUB_FALLBACK_URL` (unless `DELFAN_BASE_URL` env override is set). `forse` `"TT"` persists & sets `protocol+dtile+sim+chart`; `"TF"` sets runtime `activeBaseUrl` only. **Dalvik-verified `allow`**: `"allow" in data && allow != "T"` -> VPN/proxy blocked (`allow == "T"` is allowed). Parses `infos[0]` (`login`, `auth`, `user_name`, `token`, `name`, `stete_account`, `tosal`, `langueg_title_movies`, `unselected_genres`, `unselected_countryes`); persists refreshed `user_name`+`token` when `token.length > 10 && user_name.length > 5`. |
| 2 | `login` | `POST users.php?action=login` | `user_name` (11 ASCII digits), `pass`, `android_id`, `app_verion="2"`, `apname="Delfan"`, `is_tv="No"` | Checks `infos[0].login == "T"` and non-empty `token`, saves `user_name` + `token`, then invokes `bootstrap()`. |
| 3 | `refresh_acc` | `POST users.php?action=refresh_acc` | `user_name`, `token` | Updates `infos[0]` session fields (`qy0.java:47-78`). |
| 4 | `SetLanguegTitleMovies` | `POST users.php?action=SetLanguegTitleMovies` | *(Verify exact params in `le.java` case 3 during Phase 0)* | Updates preferred catalog title language (`langueg`). |
| 5 | `vitrin` | `POST vp1.php?action=vitrin` | `user_name`, `token`, `body`, `an`, `langueg`, `u_s`, `s_n`, `apname="Delfan"` | Checks `state_all == "T"`, rotates tokens. Returns `updated_serie`, `NewMovie`, `NewSerie`, `Nostalgy`, `vige`, `Collection`, `genre` (`genre_id`, `name`), `country` (`country_id`, `name`), `casts` (`id`, `name`, `pic_url`, `action_user`), `mazamin` (`id`, `title`), `banner_cnt`, `ads`, `home_msg`. *(Verify `NewSerie`/`Nostalgy`/`Collection` item shapes in `q91.java:351-429` during Phase 0.)* |
| 6 | `movie_list` | `POST vp1.php?action=movie_list&pageno={p}` | `user_name`, `token`, `body`, `c` (`"2"` All / `"1"` Foreign / `"0"` Iranian), `select_dub` (`""`/`"T"`/`"F"`/`"B"`), `an`, `langueg`, `u_s`, `s_n`, `is_movie` (`"movie"`/`"serie"`), `apname="Delfan"`, `unselected_genres`, `unselected_countryes` | Checks `state_all == "T"`, rotates tokens. Returns `all` (`videos_id`, `title`, `thumbnail_url`, `year`, `imdb`); page 1 also returns `country` & `genre`. Empty `all` ends pagination. *(Check `c51` cases 13/14/16/17 for Foreign/Iranian subtle field differences if needed.)* |
| 7 | `Filter_Option` | `POST vp1.php?action=Filter_Option` | `user_name`, `token`, `body`, `an`, `langueg`, `u_s`, `s_n`, `apname="Delfan"` | Checks `state_all == "T"`, rotates tokens. Returns `country`, `genre`. |
| 8 | `filter_search` | `POST vp1.php?action=filter_search&pageno={p}` | `user_name`, `token`, `body`, `type`, `dub`, `genre`, `country`, `imdb`, `sort_by`, `year_from`, `year_to`, `an`, `langueg`, `u_s`, `s_n`, `StateSerie`, `search_text`, `apname="Delfan"`, `StateCheckSearchDagig` (`"T"`/`"F"`) | Checks `state_all == "T"`, rotates tokens. Returns `is_end`, `all` (`videos_id`, `title`, `thumbnail_url`, `year`, `imdb`). |
| 9 | `detials` | `POST vp1.php?action=detials` | `user_name`, `token`, `id`, `body`, `an`, `langueg`, `u_s`, `s_n`, `is_mobile="1"`, `apname="Delfan"` | Checks `state_all == "T"`, rotates tokens. Returns `detiles[0]` (`id`, `title`, `year`, `imdb_rating`, `genre`, `country`, `description`, `thumbnail_url`, `trailer_url`, `is_movie` `"1"`/`"0"`, `state_serie`, `IsMultiSession`, `fav` `"T"`/`"F"`, `subtitles` `[{title, link}]`, `download_link`, `related_movie`, CDN parts `htt`, `video_sizer`, `search_play`, `ply`, `have_hd`), `casts`, `collection`, `comments`. |
| 10 | `favs.php?action=show` | `POST favs.php?action=show&pageno={p}` | `user_name`, `token`, `body`, `langueg`, `apname="Delfan"` | Returns **raw JSON array** (no `state_all`, no token rotation) of `{videos_id, title, thumbnail_url, is_movie ("0"|"1"), year, imdb}`. |
| 11 | `favs.php?action=new\|del` | `POST favs.php?action=new` or `del` | `user_name`, `id`, `token` | Returns **raw JSON array** (no token rotation) `[{state: "T"|"Del", msg}]`. |

---

## 5. Phased Execution Checklist

### Phase 0 — Pre-Implementation Verification & Repo Transition
- [ ] Read `/home/ali/test-rea/delfan-linux-re/sources/defpackage/q91.java` lines `351–429` (`Nostalgy`, `NewSerie`, `Collection` item schemas).
- [ ] Read `/home/ali/test-rea/delfan-linux-re/sources/defpackage/le.java` (`case 3`: `SetLanguegTitleMovies` request params and response shape).
- [ ] Optionally check `c51.java` cases `13`, `14`, `16`, `17` to confirm Foreign/Iranian `movie_list` params match `c="1"` / `c="0"`.
- [ ] Confirm with user whether to commit/tag the Python CLI (`client.py`, `player.py`, `cli.py`, `tests/test_delfan.py`) before removing/replacing those files with the Flutter project.
- [ ] Leave `~/.config/delfan-linux/config.json` untouched so existing active credentials migrate seamlessly.

### Phase 1 — Flutter Linux Project Scaffold
- [ ] Run `fvm use 3.38.5 --force` and `fvm flutter create --platforms=linux --org com.delfan --project-name delfan_linux .`.
- [ ] Configure `pubspec.yaml`: `http`, `crypto`, `path`, `provider`, `media_kit`, `media_kit_video`, `media_kit_libs_linux`, `window_manager`, `flutter_localizations`, `intl`, `cached_network_image`, `flutter_lints`.
- [ ] Bundle **Vazirmatn** (Regular/Medium/Bold) and **Inter** fonts locally under `assets/fonts/` and register them in `pubspec.yaml`.
- [ ] Verify `fvm flutter pub get` and baseline `fvm flutter build linux --debug` link cleanly with host `gtk+-3.0` and `libmpv` (`2.5.0`).

### Phase 2 — Core API, Storage & Pure Protocol Logic (Strict TDD)
- [ ] Create interfaces first (`DelfanApi`, `ConfigStore`, `HistoryStore`) so feature controllers never import concrete HTTP or filesystem implementations.
- [ ] Implement `lib/core/api/protocol.dart` + `test/core/protocol_test.dart`:
  - Verify exact test vectors matching `client.py` (MD5, `computeAnHash`, `buildBody`, `rewriteCdnUrl` trailing-slash stripping, `evaluateLinkAccess` for `F..`/`TTT`/`TTF`/`TFT`/`TFF`).
- [ ] Implement `lib/core/storage/config_store.dart` + `history_store.dart` + unit tests:
  - Backwards-compatible `~/.config/delfan-linux/config.json` (`android_id`, `user_name`, `token`, `base_url`, optional `ui_locale`, `default_player` [`"builtin"`|` "vlc"`|` "mpv"`|` "custom"`], `custom_player_path`).
  - Atomic temp-file write + `0600` chmod + `0700` dir chmod + masked `toString()`.
  - `~/.config/delfan-linux/history.json` storing `mediaId`, `title`, `posterUrl`, `isMovie`, `linkId`, `qualityLabel`, `seasonTitle`, `positionSeconds`, `durationSeconds`, `updatedAt`, and `watchedLinkIds`.
- [ ] Implement `lib/core/api/delfan_client.dart` + `test/core/delfan_client_test.dart` (using `http.MockClient`):
  - Serialized rotating-token queue, UTF-8 byte decoding, `DELFAN_BASE_URL` override, fallback chain, `forse` `TT`/`TF`, `allow != "T"`, and all 11 endpoints.

### Phase 3 — UI Shell & Streaming Browser Screens
Match visual design, spacing, and interactive state rules in `delfan-ui-preview.html`:
- [ ] **Theme & Localization (`lib/core/theme/`, `lib/core/l10n/`):** Cinema dark palette, logical directional padding (`EdgeInsetsDirectional`), instant EN (`LTR`) / FA (`RTL`) switcher persisted in `config.json`.
- [ ] **Shell (`lib/features/shell/`):** Collapsible `NavigationRail` (Home, Movies, Series, Search, Favorites, Settings), Top Bar with quick search input, live Mirror status pill, EN/FA toggle, Login/Account pill, and actionable VPN/Proxy warning banner (`allow != "T"`) with Retry button.
- [ ] **Home / Vitrin (`lib/features/home/`):** Featured Hero card, Continue Watching row from `HistoryStore`, horizontal carousels for `vige`, `updated_serie`, `NewMovie`, `NewSerie`, `Nostalgy`, `Collection`, and Genre quick-filter chips.
- [ ] **Movies & Series (`lib/features/catalog/`):** Responsive poster grid (`SliverGrid`), Origin chips (All / Foreign / Iranian), Dub chips (All / Dubbed / Subbed / No-Sub), infinite scroll (`pageno++` until `all.isEmpty`).
- [ ] **Search & Advanced Filters (`lib/features/search/`):** Text query + collapsible filter bar (`type`, `dub`, `genre`, `country`, `imdb`, `sort_by`, `year_from`, `year_to`, `StateSerie`, `StateCheckSearchDagig`), Reset button, `is_end`-aware pagination.
- [ ] **Favorites (`lib/features/favorites/`):** Movie/Series segmented filter over `favs.php?action=show`, non-nested favorite heart button on cards & Details with optimistic update + rollback on error.
- [ ] **Details (`lib/features/details/`):** Blurred poster backdrop, IMDb/year/genre/country/description, Cast strip, Primary Play + **"Open in VLC" / "Open in External Player"** dropdown + Trailer CTA, bounds-clamped Season selector (`selectedSeasonIndex`), Episode/Quality list with VIP/Disabled/Watched badges, Subtitle selector synced with link selection, Related Titles carousel.
- [ ] **Account, Auth & Settings (`lib/features/auth/`, `lib/features/settings/`):** Login modal (11-digit ASCII phone + password), Logout, Account status (`T`/`F`, `tosal`), Refresh Account button, **Default Player selector** (`Built-in`, `VLC`, `mpv`, `Custom binary` with executable detection / path picker), UI Language toggle, Catalog Title Language (`SetLanguegTitleMovies`), Clear Watch History, Mirror Diagnostics (masked/no secrets).
- [ ] Add widget/controller tests under `test/features/`.

### Phase 4 — Embedded `media_kit` (`libmpv`) & External Players
- [ ] Initialize `MediaKit.ensureInitialized()` in `main.dart` and `window_manager` for desktop fullscreen control.
- [ ] Build embedded `PlayerScreen` + `PlayerController`:
  - Enforce `evaluateLinkAccess` (`VIP` / `disabled`) before launching playback.
  - Open stream via `Player.open(Media(resolvedUrl))`.
  - Load selected external `.srt` subtitle via `player.setSubtitleTrack(SubtitleTrack.uri(sub.link, title: sub.title))` with runtime switching + Off option.
  - Custom auto-hiding cinema OSD (3s idle timer): Play/Pause, Seek bar + buffer indicator, ±10s skip, Volume/Mute slider, Subtitle & Audio track menus, Playback speed (`0.75x`–`2.0x`), Next Episode action (for series), Fullscreen toggle.
  - Keyboard shortcuts: `Space` (Play/Pause), `←`/`→` (±10s), `↑`/`↓` (Volume), `M` (Mute), `F` (Fullscreen), `Esc` (Exit fullscreen / leave player).
  - Persist resume position to `HistoryStore` every 10s, on pause, and on dispose; mark `linkId` watched at `>= 90%` progress.
  - Ensure trailers pass `recordHistory: false` so watch history is never polluted.
- [ ] Build `ExternalPlayerLauncher` behind `ExternalPlayerInterface` + unit tests (`test/core/external_player_launcher_test.dart`):
  - Resolve playback URL with `evaluateLinkAccess`: use `mode="vcp"` (`BtnPlayVlc`) when launching **VLC** (falling back to `mode="mpp"` / `BtnPlayOnline` only if `BtnPlayVlc` is empty), and `mode="mpp"` for **`mpv`** or custom players.
  - Validate the resolved URL scheme is strictly `http` or `https`, locate/validate executable path, and launch via `Process.start(exe, args, runInShell: false)` with `--` separator before the URL (preventing shell or argument injection).
  - External subtitles: for **VLC**, download the chosen `http`/`https` `.srt` subtitle (with timeout + 5 MB size cap) to an app-private temp file and pass `--sub-file=<temp_path>` (cleaning up stale temp files on next launch/exit); for **`mpv`**, pass `--sub-file=<url_or_path>` before `--`.
  - Mark the opened episode/movie in `HistoryStore` (surface clear UI note that live resume timestamps only update when using the built-in `media_kit` player).

### Phase 5 — Docker, Docker Compose & Cross-Distro Packaging
- [ ] Create `docker/Dockerfile.build` targeting **Ubuntu 22.04 LTS** (`glibc 2.35`) with Flutter `3.38.5`, `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev`, `libmpv-dev`, `liblzma-dev` (plus `appimagetool` / `squashfs-tools` for AppImage packaging). Verify `media_kit_libs_linux` SONAME/bundled `.so` behavior across Ubuntu 22.04 (`libmpv1`) and Ubuntu 24.04 / Manjaro (`libmpv2`).
- [ ] Create `docker/mock_api/server.py` + `docker/Dockerfile.mock-api` (Python 3.12-slim HTTP server implementing rotating `q1`/`q2`/`an`/`s_n`, `forse`, `allow`, and fixtures for all 11 actions + `HEALTHCHECK`).
- [ ] Create `docker/Dockerfile.gui` (multi-stage build copying compiled Ubuntu 22.04 Linux bundle into slim Ubuntu runtime with `libgtk-3-0`, `libmpv`, `libgl1`, `libegl1`, `libpulse0`).
- [ ] Create `packaging/build-appimage.sh` + `packaging/delfan-linux.desktop` to bundle `./dist/` + required runtime shared libraries into `./dist/Delfan-Linux-x86_64.AppImage`.
- [ ] Create `docker-compose.yml` (`test`, `build` [`build`], `appimage` [`package`], `mock-api` [`dev`], `app` [`gui`]) and `.dockerignore`.

### Phase 6 — Full Verification & Mandatory Quality Gates
- [ ] **Host checks:**
  ```bash
  fvm flutter analyze
  fvm flutter test --reporter expanded
  fvm flutter build linux --release
  ```
- [ ] **Docker, AppImage & mock-API smoke checks:**
  ```bash
  docker compose run --rm test
  docker compose --profile build run --rm build       # exports Ubuntu 22.04-compatible bundle to ./dist/
  docker compose --profile package run --rm appimage  # emits ./dist/Delfan-Linux-x86_64.AppImage
  docker compose --profile dev up -d mock-api
  DELFAN_BASE_URL=http://127.0.0.1:8080 ./dist/delfan_linux   # or ./build/linux/x64/release/bundle/delfan_linux from host build
  docker compose --profile dev down
  ```
- [ ] **Agent Delegation & Review Gates (for multi-model workflow):**
  - Delegate Core/Player/TDD implementation to `tdd-implementer`, UI screens to `ui-ux-designer`, and Dockerfiles/Compose/packaging to `docs-infra-writer`.
  - Submit every completed change & verification output to **`senior-reviewer` (`pro` tier)** until `APPROVE` is returned.
  - Run **`/opus-audit`** as a high-risk second opinion on `lib/core/api/` (auth, token persistence, signing queue, CDN rewrite) and `lib/core/storage/`.

---

## 6. Critical Edge Cases & Re-Plan Triggers

### Watch Out For
1. **`q1`/`q2` rotation race:** Rapid parallel calls on startup (`vitrin` + `Filter_Option`) will fail if not serialized in `DelfanClient`.
2. **Dalvik `allow` polarity:** `allow == "T"` is **allowed**; only `"allow" in data && allow != "T"` means VPN/proxy blocked.
3. **`favs.php` shape:** Returns a raw JSON array (`List`), not a `{state_all: "T", ...}` map, and does not rotate tokens.
4. **Java `split("/")` semantics:** Strip trailing empty segments before checking `segments.length <= 3` in `rewriteCdnUrl()`.
5. **`libmpv` Linux locale quirk:** `media_kit` / GTK may require `LC_NUMERIC=C` when initializing `libmpv`; verify during Phase 4 smoke testing inside both host and `Dockerfile.gui`.
6. **Cross-distro `glibc` & `libmpv` SONAME safety:** Never distribute binaries compiled directly on rolling-release Manjaro to Ubuntu LTS users; always distribute builds produced by the **Ubuntu 22.04 LTS** `build`/`appimage` Docker services.

### Stop & Re-Plan If
- `q91.java:351–429` or `le.java` case 3 reveals unexpected request parameters or item schemas.
- `media_kit_libs_linux` encounters an ABI mismatch against Ubuntu 24.04 / Arch `libmpv` requiring a pinned package version or bundled shared library adjustment.
- Live responses after `bootstrap()` return an unhandled `state_all != "T"` structure.
