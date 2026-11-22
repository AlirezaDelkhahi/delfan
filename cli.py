#!/usr/bin/env python3
from __future__ import annotations

import argparse
import getpass
from pathlib import Path
import sys
from typing import Any, Callable, Sequence

from client import (
    DEFAULT_CONFIG_PATH,
    DelfanAuthError,
    DelfanClient,
    DelfanError,
    MediaLink,
    SubtitleItem,
    UserSession,
    VideoDetails,
    get_play_flag,
    resolve_play_url,
)
from player import launch_mpv

InputFn = Callable[[str], str]
OutputFn = Callable[[str], None]
ClientFactory = Callable[[Path], Any]


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="delfan",
        description="Linux CLI client for Delfan.",
    )
    parser.add_argument(
        "--config",
        type=Path,
        default=DEFAULT_CONFIG_PATH,
        help=f"Path to config JSON file (default: {DEFAULT_CONFIG_PATH})",
    )

    subparsers = parser.add_subparsers(dest="command", required=True)

    login_parser = subparsers.add_parser("login", help="Log in with phone number and password")
    login_parser.add_argument("--phone", default=None, help="11-digit phone number")

    subparsers.add_parser("status", help="Show active server, device ID, and account status")

    search_parser = subparsers.add_parser("search", help="Search movies and series")
    search_parser.add_argument("query", nargs="?", default="", help="Search query text")
    search_parser.add_argument(
        "--type",
        dest="media_type",
        choices=("movie", "serie"),
        default="",
        help="Filter by media type",
    )
    search_parser.add_argument(
        "--dub",
        choices=("all", "dub", "sub", "nosub"),
        default="all",
        help="Filter by dub/subtitle mode",
    )
    search_parser.add_argument(
        "--exact",
        action="store_true",
        help="Enable exact title search",
    )
    search_parser.add_argument(
        "--page",
        type=int,
        default=1,
        help="Starting page number (default: 1)",
    )
    search_parser.add_argument(
        "--mode",
        choices=("mpp", "vcp"),
        default="mpp",
        help="Playback URL resolution mode (default: mpp)",
    )
    search_parser.add_argument(
        "--print-only",
        action="store_true",
        help="Print resolved stream URL instead of launching mpv",
    )

    play_parser = subparsers.add_parser("play", help="Fetch details and play a video by ID")
    play_parser.add_argument("video_id", help="Video ID to fetch and play")
    play_parser.add_argument(
        "--mode",
        choices=("mpp", "vcp"),
        default="mpp",
        help="Playback URL resolution mode (default: mpp)",
    )
    play_parser.add_argument(
        "--print-only",
        action="store_true",
        help="Print resolved stream URL instead of launching mpv",
    )

    subparsers.add_parser("logout", help="Clear saved credentials while keeping android_id and base_url")

    return parser


def _print_session_status(session: UserSession, output_fn: OutputFn) -> None:
    output_fn(f"Base URL:   {session.base_url}")
    output_fn(f"Android ID: {session.android_id}")
    output_fn(f"Logged in:  {'Yes' if session.logged_in else 'No'}")
    if session.logged_in:
        if session.user_name:
            output_fn(f"Username:   {session.user_name}")
        if session.name:
            output_fn(f"Name:       {session.name}")
        if session.stete_account:
            output_fn(f"Account:    {session.stete_account}")
        if session.tosal:
            output_fn(f"Expiry:     {session.tosal}")
    elif session.msg:
        output_fn(f"Message:    {session.msg}")


def _prompt_index(
    prompt: str,
    count: int,
    *,
    allow_zero: bool = False,
    default_zero: bool = False,
    input_fn: InputFn = input,
    output_fn: OutputFn = print,
) -> int | None:
    while True:
        raw = input_fn(prompt).strip()
        if not raw:
            if default_zero and allow_zero:
                return 0
            return None
        if raw.lower() == "q":
            return None
        if raw.isdigit():
            idx = int(raw)
            if allow_zero and idx == 0:
                return 0
            if 1 <= idx <= count:
                return idx
        low = 0 if allow_zero else 1
        output_fn(f"Invalid selection. Enter a number between {low} and {count}, or 'q' to cancel.")


def _collect_subtitles(details: VideoDetails, link: MediaLink) -> list[SubtitleItem]:
    seen: set[str] = set()
    subs: list[SubtitleItem] = []
    for sub in details.subtitles:
        url = sub.link.strip()
        if url and url not in seen:
            seen.add(url)
            subs.append(SubtitleItem(title=sub.title or url, link=url))
    link_sub = link.subtitle.strip()
    if link_sub and link_sub not in seen:
        seen.add(link_sub)
        subs.append(SubtitleItem(title="Link subtitle", link=link_sub))
    return subs


def _select_link(
    details: VideoDetails,
    *,
    mode: str = "mpp",
    input_fn: InputFn,
    output_fn: OutputFn,
) -> MediaLink | None:
    if details.is_movie:
        links = details.movie_links
        if not links:
            output_fn("No playable links available for this movie.")
            return None
        output_fn("Available qualities:")
    else:
        if not details.seasons:
            output_fn("No seasons available for this series.")
            return None
        output_fn("Seasons:")
        for idx, season in enumerate(details.seasons, start=1):
            label = season.session_title or f"Season {idx}"
            output_fn(f"  [{idx}] {label} ({len(season.links)} links)")
        season_choice = _prompt_index(
            "Select season (or 'q' to cancel): ",
            len(details.seasons),
            input_fn=input_fn,
            output_fn=output_fn,
        )
        if season_choice is None:
            return None
        selected_season = details.seasons[season_choice - 1]
        links = selected_season.links
        if not links:
            output_fn("No playable links available in this season.")
            return None
        output_fn(f"Episodes / qualities ({selected_season.session_title}):")

    for idx, item in enumerate(links, start=1):
        flag = get_play_flag(item, mode)
        size_part = f" [{item.video_size}]" if item.video_size else ""
        if flag.startswith("F"):
            tag_part = " [disabled]"
        elif flag in ("TTT", "TTF"):
            tag_part = " [VIP]"
        else:
            tag_part = ""
        output_fn(f"  [{idx}] {item.name or item.id}{size_part}{tag_part}")

    link_choice = _prompt_index(
        "Select quality/episode (or 'q' to cancel): ",
        len(links),
        input_fn=input_fn,
        output_fn=output_fn,
    )
    if link_choice is None:
        return None
    return links[link_choice - 1]


def play_video_interactive(
    delfan: Any,
    video_id: str,
    *,
    mode: str = "mpp",
    print_only: bool = False,
    input_fn: InputFn = input,
    output_fn: OutputFn = print,
    launch_mpv_fn: Callable[..., int] = launch_mpv,
) -> int:
    details: VideoDetails = delfan.get_details(video_id)
    header_parts = [details.title or f"Video {details.video_id}"]
    if details.year:
        header_parts.append(f"({details.year})")
    if details.imdb:
        header_parts.append(f"[IMDb: {details.imdb}]")
    output_fn(" ".join(header_parts))

    selected_link = _select_link(details, mode=mode, input_fn=input_fn, output_fn=output_fn)
    if selected_link is None:
        return 0

    selected_flag = get_play_flag(selected_link, mode)
    if (session := getattr(delfan, "session", None)) is not None and selected_flag in ("TTT", "TTF"):
        if not session.logged_in:
            raise DelfanAuthError("This link requires an account. Please log in first.")
        if session.stete_account != "T":
            raise DelfanAuthError("This link requires an active subscription.")

    play_url = resolve_play_url(selected_link, details.cdn, mode=mode)

    chosen_subtitle: str | None = None
    subtitles = _collect_subtitles(details, selected_link)
    if subtitles:
        output_fn("Subtitles:")
        output_fn("  [0] No subtitle")
        for idx, sub in enumerate(subtitles, start=1):
            output_fn(f"  [{idx}] {sub.title}")
        sub_choice = _prompt_index(
            "Select subtitle [0]: ",
            len(subtitles),
            allow_zero=True,
            default_zero=True,
            input_fn=input_fn,
            output_fn=output_fn,
        )
        if sub_choice is None:
            return 0
        if sub_choice > 0:
            chosen_subtitle = subtitles[sub_choice - 1].link

    if print_only:
        output_fn(play_url)
        if chosen_subtitle:
            output_fn(f"Subtitle: {chosen_subtitle}")
        return 0

    media_title = (
        f"{details.title} - {selected_link.name}"
        if details.title and selected_link.name
        else (details.title or selected_link.name or None)
    )
    return launch_mpv_fn(play_url, subtitle_url=chosen_subtitle, title=media_title)


def _cmd_search(
    delfan: Any,
    args: argparse.Namespace,
    *,
    input_fn: InputFn,
    output_fn: OutputFn,
    launch_mpv_fn: Callable[..., int],
) -> int:
    if args.page < 1:
        raise ValueError("--page must be >= 1")

    page = args.page
    dub_value = "" if args.dub == "all" else args.dub

    while True:
        items, is_end = delfan.search(
            args.query,
            media_type=args.media_type,
            dub=dub_value,
            exact=args.exact,
            page=page,
        )
        if not items:
            output_fn("No results found.")
            return 0

        output_fn(f"Results (page {page}):")
        for idx, item in enumerate(items, start=1):
            parts = [f"  [{idx}] {item.title}"]
            if item.year:
                parts.append(f"({item.year})")
            if item.imdb:
                parts.append(f"[IMDb: {item.imdb}]")
            parts.append(f"(id: {item.video_id})")
            output_fn(" ".join(parts))

        nav_hints = [f"1-{len(items)} to select"]
        if not is_end:
            nav_hints.append("'n' next page")
        if page > 1:
            nav_hints.append("'p' previous page")
        nav_hints.append("'q' quit")

        choice = input_fn(f"Choice ({', '.join(nav_hints)}): ").strip().lower()
        if choice in ("", "q"):
            return 0
        if choice == "n":
            if is_end:
                output_fn("Already on the last page.")
                continue
            page += 1
            continue
        if choice == "p":
            if page <= 1:
                output_fn("Already on the first page.")
                continue
            page -= 1
            continue
        if choice.isdigit():
            idx = int(choice)
            if 1 <= idx <= len(items):
                return play_video_interactive(
                    delfan,
                    items[idx - 1].video_id,
                    mode=args.mode,
                    print_only=args.print_only,
                    input_fn=input_fn,
                    output_fn=output_fn,
                    launch_mpv_fn=launch_mpv_fn,
                )
        output_fn("Invalid choice.")


def main(
    argv: Sequence[str] | None = None,
    *,
    client_factory: ClientFactory | None = None,
    input_fn: InputFn = input,
    getpass_fn: InputFn = getpass.getpass,
    output_fn: OutputFn = print,
    error_fn: OutputFn | None = None,
    launch_mpv_fn: Callable[..., int] = launch_mpv,
) -> int:
    err_out = error_fn if error_fn is not None else (lambda msg: print(msg, file=sys.stderr))
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)
    factory = client_factory if client_factory is not None else (lambda p: DelfanClient(config_path=p))

    try:
        delfan = factory(args.config)

        if args.command == "login":
            phone = args.phone if args.phone is not None else input_fn("Phone (11 digits): ")
            password = getpass_fn("Password: ")
            session = delfan.login(phone, password)
            output_fn("Login successful.")
            _print_session_status(session, output_fn)
            return 0

        if args.command == "status":
            session = delfan.bootstrap()
            _print_session_status(session, output_fn)
            return 0

        if args.command == "logout":
            delfan.logout()
            output_fn("Logged out. Saved credentials cleared; android_id and base_url preserved.")
            return 0

        if args.command == "search":
            return _cmd_search(
                delfan,
                args,
                input_fn=input_fn,
                output_fn=output_fn,
                launch_mpv_fn=launch_mpv_fn,
            )

        if args.command == "play":
            return play_video_interactive(
                delfan,
                args.video_id,
                mode=args.mode,
                print_only=args.print_only,
                input_fn=input_fn,
                output_fn=output_fn,
                launch_mpv_fn=launch_mpv_fn,
            )

        err_out(f"Unknown command: {args.command}")
        return 2
    except KeyboardInterrupt:
        err_out("\nInterrupted.")
        return 130
    except EOFError:
        output_fn("")
        return 0
    except (DelfanError, OSError, ValueError) as exc:
        err_out(f"Error: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
