from __future__ import annotations

from dataclasses import dataclass, field
import hashlib
import json
import os
from pathlib import Path
import random
import secrets
import tempfile
import time
from typing import Any
from urllib.parse import urlparse

import requests

DEFAULT_BASE_URL = "http://googfilmazappfordownfilmmedis.xyz"
GITHUB_FALLBACK_URL = "https://raw.githubusercontent.com/fj2016/delfa/main/list"
API_KEY = "pwep5d4sdoe0ewsosa7d563d"
APP_VERSION_SALT = "c215sfxd545fgs"
APP_VERSION = "2"
VERSION_SP = "ورژن 2"
APP_NAME = "Delfan"
DEFAULT_CONFIG_PATH = Path.home() / ".config" / "delfan-linux" / "config.json"
DEFAULT_TIMEOUT = 15


class DelfanError(Exception):
    """Base exception for Delfan client errors."""


class DelfanNetworkError(DelfanError):
    """Raised when network requests or fallback resolution fail."""


class DelfanAPIError(DelfanError):
    """Raised when the Delfan API returns an error or invalid payload."""


class DelfanAuthError(DelfanError):
    """Raised when authentication or credential validation fails."""


@dataclass
class DelfanConfig:
    android_id: str
    user_name: str = ""
    token: str = field(default="", repr=False)
    base_url: str = DEFAULT_BASE_URL

    def __repr__(self) -> str:
        redacted = "***" if self.token else ""
        return (
            f"DelfanConfig(android_id={self.android_id!r}, "
            f"user_name={self.user_name!r}, token={redacted!r}, "
            f"base_url={self.base_url!r})"
        )


@dataclass
class CdnRewriteParts:
    htt: str = ""
    video_sizer: str = ""
    search_play: str = ""
    ply: str = ""
    have_hd: str = ""


@dataclass
class UserSession:
    logged_in: bool
    user_name: str = ""
    name: str = ""
    stete_account: str = ""
    tosal: str = ""
    langueg_title_movies: str = ""
    unselected_genres: str = ""
    unselected_countryes: str = ""
    msg: str = ""
    base_url: str = ""
    android_id: str = ""


@dataclass
class SearchItem:
    video_id: str
    title: str
    year: str = ""
    imdb: str = ""
    thumbnail_url: str = ""


@dataclass
class SubtitleItem:
    title: str
    link: str


@dataclass
class MediaLink:
    id: str
    name: str
    link: str
    subtitle: str = ""
    video_size: str = ""
    end: str = ""
    btn_play_online: str = ""
    btn_play_vlc: str = ""
    btn_play_mx: str = ""


@dataclass
class Season:
    session_title: str
    links: list[MediaLink] = field(default_factory=list)


@dataclass
class VideoDetails:
    video_id: str
    title: str
    is_movie: bool
    cdn: CdnRewriteParts
    subtitles: list[SubtitleItem] = field(default_factory=list)
    movie_links: list[MediaLink] = field(default_factory=list)
    seasons: list[Season] = field(default_factory=list)
    year: str = ""
    imdb: str = ""


def _is_valid_http_url(url: str) -> bool:
    parsed = urlparse(url)
    return parsed.scheme in ("http", "https") and bool(parsed.netloc)


def md5_hex(text: str) -> str:
    return hashlib.md5(text.encode("utf-8")).hexdigest()


def compute_an_hash(q1: str | int, q2: str | int) -> str:
    return md5_hex(str(int(q2) + int(q1) + 101))


def build_endpoint_url(
    base_url: str,
    endpoint: str,
    action: str,
    api_key: str = API_KEY,
) -> str:
    return f"{base_url.rstrip('/')}/app-plus/{endpoint}.php?key={api_key}&action={action}"


def build_body(
    auth: str,
    rand_int: int | None = None,
    timestamp: str | None = None,
) -> str:
    if rand_int is None:
        rand_int = random.randint(0, 499)
    if timestamp is None:
        timestamp = time.strftime("%a %b %d %H:%M:%S %Z %Y")
    return (
        md5_hex(f"{rand_int}cotation")
        + f"{auth}fdaa94a151e2c5d474a290e8"
        + auth
        + "y87mdjsodon"
        + APP_VERSION_SALT
        + md5_hex(f"{timestamp}cotation")
    )


def rewrite_cdn_url(url: str, parts: CdnRewriteParts) -> str:
    if not url or len(url) <= 10 or not parts.htt:
        return url
    segments = url.split("/")
    while segments and segments[-1] == "":
        segments.pop()
    if len(segments) <= 3:
        return url
    path_suffix = "/".join(segments[3:])
    return f"{parts.htt}{parts.video_sizer}{parts.search_play}{parts.ply}{parts.have_hd}{path_suffix}"


def get_play_flag(link_item: MediaLink, mode: str = "mpp") -> str:
    if mode == "mpp":
        return link_item.btn_play_online
    if mode == "vcp":
        return link_item.btn_play_vlc
    raise ValueError(f"Unsupported playback mode: {mode!r} (expected 'mpp' or 'vcp')")


def resolve_play_url(
    link_item: MediaLink,
    cdn: CdnRewriteParts,
    mode: str = "mpp",
    force_rewrite: bool = False,
) -> str:
    flag = get_play_flag(link_item, mode)
    if not link_item.link or not link_item.link.strip():
        raise DelfanAPIError("Playable link URL is empty.")
    if not force_rewrite and flag.startswith("F"):
        raise DelfanAPIError(
            f"Playback mode '{mode}' is disabled for this link (flag={flag})."
        )

    if force_rewrite or flag in ("TFT", "TTT"):
        return rewrite_cdn_url(f"{link_item.link}{link_item.end}&s={mode}", cdn)
    return link_item.link


def _should_restrict_dir_mode(directory: Path) -> bool:
    resolved = directory.resolve()
    protected = {
        Path("/").resolve(),
        Path("/tmp").resolve(),
        Path.home().resolve(),
        (Path.home() / ".config").resolve(),
    }
    return resolved not in protected


def save_config(config: DelfanConfig, path: Path = DEFAULT_CONFIG_PATH) -> None:
    cfg_path = Path(path)
    cfg_path.parent.mkdir(parents=True, exist_ok=True)
    if _should_restrict_dir_mode(cfg_path.parent):
        try:
            os.chmod(cfg_path.parent, 0o700)
        except PermissionError:
            pass

    payload = {
        "android_id": config.android_id,
        "user_name": config.user_name,
        "token": config.token,
        "base_url": config.base_url,
    }

    tmp_path: str | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=cfg_path.parent,
            prefix=".config.",
            suffix=".tmp",
            delete=False,
        ) as tmp_file:
            tmp_path = tmp_file.name
            json.dump(payload, tmp_file, ensure_ascii=False, indent=2)
            tmp_file.write("\n")
            tmp_file.flush()
            os.fsync(tmp_file.fileno())
        os.chmod(tmp_path, 0o600)
        os.replace(tmp_path, cfg_path)
    except Exception:
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        raise


def load_config(path: Path = DEFAULT_CONFIG_PATH) -> DelfanConfig:
    cfg_path = Path(path)
    needs_save = False

    if cfg_path.exists():
        try:
            raw = json.loads(cfg_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise DelfanError(f"Failed to read config at {cfg_path}: {exc}") from exc
        if not isinstance(raw, dict):
            raise DelfanError(f"Invalid config format at {cfg_path}: expected JSON object")

        android_id = str(raw.get("android_id") or "").strip()
        if not android_id:
            android_id = secrets.token_hex(8)
            needs_save = True

        base_url = str(raw.get("base_url") or "").strip()
        if not base_url or not _is_valid_http_url(base_url):
            base_url = DEFAULT_BASE_URL
            needs_save = True

        config = DelfanConfig(
            android_id=android_id,
            user_name=str(raw.get("user_name") or ""),
            token=str(raw.get("token") or ""),
            base_url=base_url,
        )
    else:
        config = DelfanConfig(
            android_id=secrets.token_hex(8),
            user_name="",
            token="",
            base_url=DEFAULT_BASE_URL,
        )
        needs_save = True

    if needs_save:
        save_config(config, cfg_path)
    return config


def _parse_json_list(value: Any) -> list[Any]:
    if value is None:
        return []
    if isinstance(value, list):
        return value
    if isinstance(value, str):
        stripped = value.strip()
        if not stripped:
            return []
        try:
            parsed = json.loads(stripped)
        except json.JSONDecodeError as exc:
            raise DelfanAPIError(f"Invalid nested JSON array in response: {exc}") from exc
        if isinstance(parsed, list):
            return parsed
        return []
    return []


def _get_str(mapping: dict[str, Any], *keys: str, default: str = "") -> str:
    for key in keys:
        if key in mapping and mapping[key] is not None:
            val = str(mapping[key])
            if val != "":
                return val
    return default


def _parse_media_link(item: dict[str, Any]) -> MediaLink:
    return MediaLink(
        id=str(item.get("id") or ""),
        name=str(item.get("name") or ""),
        link=str(item.get("link") or ""),
        subtitle=str(item.get("subtitle") or ""),
        video_size=str(item.get("video_size") or ""),
        end=str(item.get("end") or ""),
        btn_play_online=str(item.get("BtnPlayOnline") or ""),
        btn_play_vlc=str(item.get("BtnPlayVlc") or ""),
        btn_play_mx=str(item.get("BtnPlayMx") or ""),
    )


class DelfanClient:
    def __init__(
        self,
        config_path: Path = DEFAULT_CONFIG_PATH,
        session: Any | None = None,
        timeout: int | float = DEFAULT_TIMEOUT,
    ) -> None:
        self.config_path = Path(config_path)
        self.config = load_config(self.config_path)
        self.http = session if session is not None else requests.Session()
        self.timeout = timeout

        self.base_url: str = self.config.base_url
        self.body: str = ""
        self.q1: str = ""
        self.q2: str = ""
        self.an: str = ""
        self.u_s: str = ""
        self.s_n: str = ""
        self.langueg: str = ""
        self.cdn: CdnRewriteParts = CdnRewriteParts()
        self.session: UserSession | None = None

    def _save_config(self) -> None:
        save_config(self.config, self.config_path)

    def _decode_json_response(self, response: Any) -> dict[str, Any]:
        try:
            text = response.content.decode("utf-8")
            parsed = json.loads(text)
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise DelfanAPIError(f"Failed to decode UTF-8 JSON response: {exc}") from exc
        if not isinstance(parsed, dict):
            raise DelfanAPIError("Expected JSON object response from server")
        return parsed

    def _post_json(self, url: str, data: dict[str, str]) -> dict[str, Any]:
        try:
            resp = self.http.post(url, data=data, timeout=self.timeout)
            resp.raise_for_status()
        except requests.RequestException as exc:
            raise DelfanNetworkError(f"Request failed for {url}: {exc}") from exc
        return self._decode_json_response(resp)

    def _fetch_github_fallback_url(self) -> str:
        try:
            resp = self.http.get(GITHUB_FALLBACK_URL, timeout=self.timeout)
            resp.raise_for_status()
            raw = resp.content.decode("utf-8")
        except (requests.RequestException, UnicodeDecodeError) as exc:
            raise DelfanNetworkError(f"Failed to fetch fallback URL from GitHub: {exc}") from exc

        cleaned = raw.replace(" ", "").replace("\n", "").replace("\r", "")
        if len(cleaned) <= 6 or not _is_valid_http_url(cleaned):
            raise DelfanNetworkError("Fallback URL from GitHub is invalid")
        return cleaned

    def _post_with_fallback(
        self,
        endpoint: str,
        action: str,
        data: dict[str, str],
    ) -> dict[str, Any]:
        errors: list[str] = []

        # 1. Try active base_url
        primary_url = build_endpoint_url(self.base_url, endpoint, action)
        try:
            return self._post_json(primary_url, data)
        except (DelfanNetworkError, DelfanAPIError) as exc:
            errors.append(str(exc))

        # 2. Try DEFAULT_BASE_URL if different
        if self.base_url.rstrip("/") != DEFAULT_BASE_URL.rstrip("/"):
            default_url = build_endpoint_url(DEFAULT_BASE_URL, endpoint, action)
            try:
                result = self._post_json(default_url, data)
                self.base_url = DEFAULT_BASE_URL
                return result
            except (DelfanNetworkError, DelfanAPIError) as exc:
                errors.append(str(exc))

        # 3. Try GitHub fallback list
        fallback_base = self._fetch_github_fallback_url()
        fallback_url = build_endpoint_url(fallback_base, endpoint, action)
        try:
            result = self._post_json(fallback_url, data)
        except (DelfanNetworkError, DelfanAPIError) as exc:
            errors.append(str(exc))
            raise DelfanNetworkError(
                f"All endpoints failed for {endpoint}/{action}: {'; '.join(errors)}"
            ) from exc

        self.base_url = fallback_base
        self.config.base_url = fallback_base
        self._save_config()
        return result

    def _update_rotating_tokens(self, data: dict[str, Any]) -> None:
        q1 = data.get("q1")
        q2 = data.get("q2")
        if q1 is not None and q2 is not None and str(q1).strip() != "" and str(q2).strip() != "":
            try:
                self.q1 = str(q1).strip()
                self.q2 = str(q2).strip()
                self.an = compute_an_hash(self.q1, self.q2)
            except ValueError as exc:
                raise DelfanAPIError(f"Invalid rotating token values q1/q2: {exc}") from exc
        if "tx_size" in data and data["tx_size"] is not None:
            self.s_n = str(data["tx_size"])

    def bootstrap(self) -> UserSession:
        payload = {
            "user_name": self.config.user_name,
            "token": self.config.token,
            "android_id": self.config.android_id,
            "app_verion": APP_VERSION,
            "version_sp": VERSION_SP,
            "is_tv": "No",
            "apname": APP_NAME,
        }
        data = self._post_with_fallback("users", "login", payload)
        config_dirty = False

        forse = str(data.get("forse") or "")
        if forse in ("TT", "TF"):
            forced_url = (
                str(data.get("protocol") or "")
                + str(data.get("dtile") or "")
                + str(data.get("sim") or "")
                + str(data.get("chart") or "")
            ).strip()
            if len(forced_url) > 10 and _is_valid_http_url(forced_url):
                self.base_url = forced_url
                if forse == "TT":
                    self.config.base_url = forced_url
                    config_dirty = True

        if "allow" in data and str(data.get("allow") or "") != "T":
            if config_dirty:
                self._save_config()
            allow_val = str(data.get("allow") or "")
            raise DelfanAPIError(
                f"Access blocked by server (allow={allow_val}). Please disable your VPN/proxy and retry."
            )

        infos = _parse_json_list(data.get("infos"))
        if not infos or not isinstance(infos[0], dict):
            raise DelfanAPIError("Missing infos entry in bootstrap response")
        info = infos[0]

        auth = str(info.get("auth") or "")
        self.body = build_body(auth)
        self.u_s = str(data.get("night_mode") or "")
        self.s_n = str(data.get("tx_size") or "")
        self._update_rotating_tokens(data)

        if str(info.get("login") or "") == "T":
            user_name = str(info.get("user_name") or "")
            token = str(info.get("token") or "")
            name = str(info.get("name") or "")
            stete_account = str(info.get("stete_account") or "")
            tosal = str(info.get("tosal") or "")
            langueg = str(info.get("langueg_title_movies") or "")
            unselected_genres = str(info.get("unselected_genres") or "")
            unselected_countryes = str(info.get("unselected_countryes") or "")

            self.langueg = langueg
            if len(token) > 10 and len(user_name) > 5:
                if self.config.user_name != user_name or self.config.token != token:
                    self.config.user_name = user_name
                    self.config.token = token
                    config_dirty = True

            session_info = UserSession(
                logged_in=True,
                user_name=user_name or self.config.user_name,
                name=name,
                stete_account=stete_account,
                tosal=tosal,
                langueg_title_movies=langueg,
                unselected_genres=unselected_genres,
                unselected_countryes=unselected_countryes,
                msg=str(info.get("msg") or ""),
                base_url=self.base_url,
                android_id=self.config.android_id,
            )
        else:
            self.langueg = ""
            session_info = UserSession(
                logged_in=False,
                user_name=self.config.user_name,
                msg=str(info.get("msg") or ""),
                base_url=self.base_url,
                android_id=self.config.android_id,
            )

        if config_dirty:
            self._save_config()

        self.session = session_info
        return session_info

    def login(self, phone: str, password: str) -> UserSession:
        clean_phone = phone.strip()
        if not (clean_phone.isascii() and clean_phone.isdigit() and len(clean_phone) == 11):
            raise DelfanAuthError("Phone number must be exactly 11 digits.")
        if not password:
            raise DelfanAuthError("Password cannot be empty.")

        payload = {
            "user_name": clean_phone,
            "pass": password,
            "android_id": self.config.android_id,
            "app_verion": APP_VERSION,
            "apname": APP_NAME,
            "is_tv": "No",
        }
        data = self._post_with_fallback("users", "login", payload)
        infos = _parse_json_list(data.get("infos"))
        if not infos or not isinstance(infos[0], dict):
            raise DelfanAPIError("Missing infos entry in login response")
        info = infos[0]

        login_status = str(info.get("login") or "")
        if login_status != "T":
            msg = str(info.get("msg") or f"Login failed (status={login_status})")
            raise DelfanAuthError(msg)

        user_name = str(info.get("user_name") or clean_phone)
        token = str(info.get("token") or "")
        if not token:
            raise DelfanAuthError("Login succeeded but server returned an empty token.")

        self.config.user_name = user_name
        self.config.token = token
        self._save_config()

        return self.bootstrap()

    def logout(self) -> None:
        self.config.user_name = ""
        self.config.token = ""
        self._save_config()
        self.body = ""
        self.q1 = ""
        self.q2 = ""
        self.an = ""
        self.u_s = ""
        self.s_n = ""
        self.langueg = ""
        self.cdn = CdnRewriteParts()
        self.session = None

    def _ensure_bootstrapped(self) -> None:
        if not self.body:
            self.bootstrap()

    def search(
        self,
        query: str = "",
        *,
        media_type: str = "",
        dub: str = "",
        genre: str = "",
        country: str = "",
        imdb: str = "",
        sort_by: str = "",
        year_from: str = "",
        year_to: str = "",
        state_serie: str = "",
        exact: bool = False,
        page: int = 1,
    ) -> tuple[list[SearchItem], bool]:
        if page < 1:
            raise ValueError("page must be >= 1")
        self._ensure_bootstrapped()

        url = f"{build_endpoint_url(self.base_url, 'vp1', 'filter_search')}&pageno={page}"
        payload = {
            "user_name": self.config.user_name,
            "token": self.config.token,
            "body": self.body,
            "type": media_type,
            "dub": dub,
            "genre": genre,
            "country": country,
            "imdb": imdb,
            "sort_by": sort_by,
            "year_from": year_from,
            "year_to": year_to,
            "an": self.an,
            "langueg": self.langueg,
            "u_s": self.u_s,
            "s_n": self.s_n,
            "StateSerie": state_serie,
            "search_text": query,
            "apname": APP_NAME,
            "StateCheckSearchDagig": "T" if exact else "F",
        }
        data = self._post_json(url, payload)
        if str(data.get("state_all") or "") != "T":
            raise DelfanAPIError(str(data.get("msg") or "Search request failed"))

        self._update_rotating_tokens(data)

        raw_items = _parse_json_list(data.get("all"))
        items: list[SearchItem] = []
        for entry in raw_items:
            if not isinstance(entry, dict):
                continue
            items.append(
                SearchItem(
                    video_id=_get_str(entry, "videos_id", "video_id", "id"),
                    title=_get_str(entry, "title", "name"),
                    year=_get_str(entry, "year"),
                    imdb=_get_str(entry, "imdb"),
                    thumbnail_url=_get_str(entry, "thumbnail_url", "img", "image", "poster"),
                )
            )
        is_end = (str(data.get("is_end") or "") == "T") or (not items)
        return items, is_end

    def get_details(self, video_id: str) -> VideoDetails:
        clean_video_id = str(video_id).strip()
        if not clean_video_id:
            raise ValueError("video_id must not be empty")
        self._ensure_bootstrapped()

        url = build_endpoint_url(self.base_url, "vp1", "detials")
        payload = {
            "user_name": self.config.user_name,
            "token": self.config.token,
            "id": clean_video_id,
            "body": self.body,
            "an": self.an,
            "langueg": self.langueg,
            "u_s": self.u_s,
            "s_n": self.s_n,
            "is_mobile": "1",
            "apname": APP_NAME,
        }
        data = self._post_json(url, payload)
        if str(data.get("state_all") or "") != "T":
            raise DelfanAPIError(str(data.get("msg") or "Details request failed"))

        self._update_rotating_tokens(data)

        detiles = _parse_json_list(data.get("detiles"))
        if not detiles or not isinstance(detiles[0], dict):
            raise DelfanAPIError("Missing detiles entry in details response")
        detail = detiles[0]

        cdn = CdnRewriteParts(
            htt=str(detail.get("htt") or ""),
            video_sizer=str(detail.get("video_sizer") or ""),
            search_play=str(detail.get("search_play") or ""),
            ply=str(detail.get("ply") or ""),
            have_hd=str(detail.get("have_hd") or ""),
        )
        self.cdn = cdn

        subtitles: list[SubtitleItem] = []
        for sub_obj in _parse_json_list(detail.get("subtitles")):
            if not isinstance(sub_obj, dict):
                continue
            sub_link = str(sub_obj.get("link") or "").strip()
            if not sub_link:
                continue
            sub_title = str(sub_obj.get("title") or sub_link)
            subtitles.append(SubtitleItem(title=sub_title, link=sub_link))

        is_movie = str(detail.get("is_movie") or "") == "1"
        raw_download = _parse_json_list(detail.get("download_link"))

        movie_links: list[MediaLink] = []
        seasons: list[Season] = []
        if is_movie:
            for link_obj in raw_download:
                if isinstance(link_obj, dict):
                    movie_links.append(_parse_media_link(link_obj))
        else:
            for season_obj in raw_download:
                if not isinstance(season_obj, dict):
                    continue
                session_title = str(season_obj.get("session_title") or "")
                raw_links = _parse_json_list(season_obj.get("links"))
                links = [_parse_media_link(obj) for obj in raw_links if isinstance(obj, dict)]
                seasons.append(Season(session_title=session_title, links=links))

        return VideoDetails(
            video_id=_get_str(detail, "id", default=clean_video_id),
            title=_get_str(detail, "title", "name"),
            is_movie=is_movie,
            cdn=cdn,
            subtitles=subtitles,
            movie_links=movie_links,
            seasons=seasons,
            year=_get_str(detail, "year"),
            imdb=_get_str(detail, "imdb_rating", "imdb"),
        )
