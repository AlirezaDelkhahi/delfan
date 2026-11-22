from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
from typing import Sequence


def build_mpv_command(
    stream_url: str,
    *,
    subtitle_url: str | None = None,
    title: str | None = None,
    mpv_bin: str = "mpv",
    extra_args: Sequence[str] | None = None,
) -> list[str]:
    clean_url = stream_url.strip() if isinstance(stream_url, str) else ""
    if not clean_url:
        raise ValueError("stream_url must be a non-empty string")
    if not mpv_bin or not mpv_bin.strip():
        raise ValueError("mpv_bin must be a non-empty string")

    cmd: list[str] = [mpv_bin]
    if title:
        cmd.append(f"--force-media-title={title}")
    if subtitle_url and subtitle_url.strip():
        cmd.append(f"--sub-file={subtitle_url.strip()}")
    if extra_args:
        cmd.extend(extra_args)
    cmd.extend(["--", clean_url])
    return cmd


def _resolve_mpv_binary(mpv_bin: str) -> str:
    if not mpv_bin or not mpv_bin.strip():
        raise FileNotFoundError("mpv binary path must not be empty")

    if os.path.sep in mpv_bin or Path(mpv_bin).is_absolute():
        if os.path.isfile(mpv_bin) and os.access(mpv_bin, os.X_OK):
            return mpv_bin
        raise FileNotFoundError(f"mpv executable not found or not executable: {mpv_bin}")

    resolved = shutil.which(mpv_bin)
    if not resolved:
        raise FileNotFoundError(
            f"'{mpv_bin}' was not found in PATH. Install mpv (e.g. via your package manager) to play streams."
        )
    return resolved


def launch_mpv(
    stream_url: str,
    *,
    subtitle_url: str | None = None,
    title: str | None = None,
    mpv_bin: str = "mpv",
    extra_args: Sequence[str] | None = None,
) -> int:
    resolved_bin = _resolve_mpv_binary(mpv_bin)
    cmd = build_mpv_command(
        stream_url,
        subtitle_url=subtitle_url,
        title=title,
        mpv_bin=resolved_bin,
        extra_args=extra_args,
    )
    proc = subprocess.run(cmd, check=False)
    return int(proc.returncode)
