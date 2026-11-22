# Delfan Linux

Linux client for Delfan.

## Overview & Project Status

- **Available today:** A **Python 3 CLI client and `mpv` launcher** ([`cli.py`](cli.py), [`client.py`](client.py), [`player.py`](player.py)) supporting authentication, paginated search, season/episode/quality/subtitle selection, stream URL resolution, and playback via `mpv`.
- **Planned next:** A **Flutter Linux + `media_kit` (`libmpv`) desktop GUI** with external player support (`VLC`, `mpv`, or custom binary) and **Docker / Ubuntu 22.04 LTS AppImage** cross-distro packaging, tracked in [`PLAN.md`](PLAN.md).

## Features (Current Python CLI)

- **Authentication & session bootstrap:** 11-digit phone number + password login and session bootstrap with automatic mirror fallback (saved `base_url` -> default mirror -> GitHub fallback list).
- **Secure atomic config persistence:** Stores config in `~/.config/delfan-linux/config.json` using atomic temporary-file replacement with `0700` directory permissions and `0600` file permissions.
- **Interactive paginated search:** Search movies and series with media type (`movie` / `serie`), dub/subtitle (`all` / `dub` / `sub` / `nosub`), exact-match (`--exact`), and starting page (`--page`) filters.
- **Interactive media & subtitle selection:** Choose seasons (for series), qualities/episodes (showing `[VIP]` and `[disabled]` link tags when applicable), and subtitles (`[0] No subtitle` or available subtitle tracks).
- **Playback resolution & `mpv` integration:** Resolves playback URLs in `mpp` or `vcp` mode, with `--print-only` to print the resolved stream URL (and subtitle URL, if chosen) or direct playback through `mpv` using `--force-media-title`, `--sub-file`, and the `--` argument separator.

## Requirements & Installation

- **Python:** Python 3.10+ (uses `from __future__ import annotations` and `X | Y` union type syntax)
- **Python package:** `requests`
- **Media player:** `mpv` available in `PATH` (required for playback; `--print-only` works without `mpv`)

### Installing Dependencies

**Manjaro / Arch Linux:**

```bash
sudo pacman -S python-requests mpv
```

**Ubuntu / Debian:**

```bash
sudo apt install python3-requests mpv
```

**Or install `requests` via `pip`:**

```bash
pip install requests
```

## CLI Usage

The global `--config PATH` option must appear **before** the subcommand (default: `~/.config/delfan-linux/config.json`).

```text
python3 cli.py [--config PATH] <command> ...
```

### Commands

- **Log in with 11-digit phone number and password:**

  ```bash
  python3 cli.py login [--phone PHONE]
  ```

- **Show active server, device ID, and account status:**

  ```bash
  python3 cli.py status
  ```

- **Search movies and series:**

  ```bash
  python3 cli.py search [QUERY] [--type movie|serie] [--dub all|dub|sub|nosub] [--exact] [--page N] [--mode mpp|vcp] [--print-only]
  ```

- **Fetch details and play a video by ID:**

  ```bash
  python3 cli.py play VIDEO_ID [--mode mpp|vcp] [--print-only]
  ```

- **Log out (clears `user_name` and `token` while keeping `android_id` and `base_url`):**

  ```bash
  python3 cli.py logout
  ```

### Interactive Controls & Link Tags

- **During `search`:**
  - Enter `1-N` to select a result and proceed to playback selection.
  - Enter `n` for the next page (when available) or `p` for the previous page (when on page `> 1`).
  - Enter `q` (or press Enter) to quit.
- **During `play` (and after picking a `search` result):**
  - Series prompt for a season first, then an episode/quality; movies prompt directly for a quality.
  - `[VIP]` links require a logged-in session with an active account (`stete_account == "T"`).
  - `[disabled]` links are blocked for the selected playback mode (`mpp` or `vcp`).
  - When subtitles are available, select `[0]` for **No subtitle** (default on Enter) or `1-N` to pass the chosen subtitle to `mpv` (or print it with `--print-only`).

## Configuration & Troubleshooting

### Configuration File

On first run, the CLI creates `~/.config/delfan-linux/config.json` (with `0700` directory and `0600` file permissions) containing:

- `android_id` (auto-generated 16-character hex device identifier if missing)
- `user_name`
- `token`
- `base_url`

Never share your `config.json` or `token`.

### Common Issues

- **VPN / Proxy blocked:**
  If the server rejects the connection with:
  `Access blocked by server (allow=...). Please disable your VPN/proxy and retry.`
  disable your VPN or proxy and run the command again.
- **`mpv` not found in `PATH`:**
  If playback fails with `'mpv' was not found in PATH. Install mpv (e.g. via your package manager) to play streams.`, install `mpv` using your distro's package manager or pass `--print-only` to inspect the resolved stream URL instead.

## Repository Structure & Testing

```text
.
├── cli.py                 # CLI entrypoint, argument parser, and interactive prompts
├── client.py              # Delfan API client, fallback resolution, CDN URL rewrite, config persistence
├── player.py              # Safe mpv command builder and subprocess launcher
├── tests/
│   └── test_delfan.py     # Unit tests (mocked HTTP/I/O, no live credentials required)
├── PLAN.md                # Roadmap for Flutter Linux desktop GUI & Docker packaging
└── README.md              # Project documentation
```

Run the unit test suite and syntax check:

```bash
python3 -m unittest discover -s tests -v
python3 -m py_compile client.py player.py cli.py tests/test_delfan.py
```

## Roadmap (Desktop GUI & Docker)

The next phase of this repository replaces/upgrades the CLI workflow into a full desktop application tracked in [`PLAN.md`](PLAN.md):

- **Flutter Linux + `media_kit` (`libmpv`)** embedded player with RTL Persian / LTR English localization and watch history/resume support.
- **External player launcher** supporting `VLC`, `mpv`, or a custom binary alongside existing `~/.config/delfan-linux/config.json` session compatibility.
- **Reproducible Ubuntu 22.04 LTS Docker builds**, portable **x86_64 AppImage** packaging, and an offline **`mock-api`** container for development and testing.
