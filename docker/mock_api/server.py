#!/usr/bin/env python3
"""Offline stateful mock Delfan API server (Python 3.12 stdlib only).

Implements all 11 Delfan endpoints plus /health, /list, PNG posters, SRT
subtitles, and minimal stub MP4 responses so the Flutter Linux app can run
offline. Contains zero real credentials or APK secrets.
"""

from __future__ import annotations

from dataclasses import dataclass, field
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import random
import re
import struct
import threading
import urllib.parse
import zlib


HOST_SANITIZE_RE = re.compile(r"^[a-zA-Z0-9._:-]+$")

# Minimal valid ftyp+free ISO Base Media container header for mock video routes.
MOCK_MP4_STUB = (
    b"\x00\x00\x00\x18ftypmp42\x00\x00\x00\x00mp42isom"
    b"\x00\x00\x00\x08free"
)

_POSTER_CACHE: dict[str, bytes] = {}
_POSTER_LOCK = threading.Lock()


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    chunk = tag + data
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", zlib.crc32(chunk) & 0xFFFFFFFF)


def make_mock_poster_png(label: str, width: int = 120, height: int = 180) -> bytes:
    with _POSTER_LOCK:
        cached = _POSTER_CACHE.get(label)
        if cached is not None:
            return cached

    seed = int.from_bytes(hashlib.md5(label.encode("utf-8")).digest()[:4], "big")
    accent_r = 160 + (seed % 90)
    accent_g = 40 + ((seed >> 8) % 140)
    accent_b = 45 + ((seed >> 16) % 160)

    raw_rows = bytearray()
    for y in range(height):
        raw_rows.append(0)  # Filter type 0 (None)
        t = y / max(1, height - 1)
        row_r = int(16 + t * (accent_r - 16))
        row_g = int(20 + t * (accent_g - 20))
        row_b = int(34 + t * (accent_b - 34))
        for _ in range(width):
            raw_rows.extend((row_r, row_g, row_b))

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=6)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", idat)
        + _png_chunk(b"IEND", b"")
    )
    with _POSTER_LOCK:
        _POSTER_CACHE[label] = png_bytes
    return png_bytes


GENRES = [
    {"genre_id": "1", "name": "اکشن"},
    {"genre_id": "2", "name": "درام"},
    {"genre_id": "3", "name": "علمی-تخیلی"},
    {"genre_id": "4", "name": "کمدی"},
    {"genre_id": "5", "name": "هیجان‌انگیز"},
]

COUNTRIES = [
    {"country_id": "1", "name": "آمریکا"},
    {"country_id": "2", "name": "ایران"},
    {"country_id": "3", "name": "بریتانیا"},
    {"country_id": "4", "name": "کره جنوبی"},
]

CASTS = [
    {
        "id": "101",
        "name": "آرش نادری",
        "pic_url": "/mock-media/poster/cast-101.png",
        "action_user": "actor",
    },
    {
        "id": "102",
        "name": "سارا کریمی",
        "pic_url": "/mock-media/poster/cast-102.png",
        "action_user": "actor",
    },
    {
        "id": "103",
        "name": "Elena Vance",
        "pic_url": "/mock-media/poster/cast-103.png",
        "action_user": "director",
    },
]

MAZAMIN = [
    {"id": "1", "title": "برگزیده هفته"},
    {"id": "2", "title": "سینمای کلاسیک"},
]

COLLECTIONS = [
    {
        "id": "col-1",
        "title": "برترین‌های علمی‌تخیلی",
        "title_en": "Sci-Fi Essentials",
        "thumbnail_url": "/mock-media/poster/col-1.png",
        "item_ids": ["1001", "2001"],
    },
    {
        "id": "col-2",
        "title": "آرشیو کلاسیک و معمایی",
        "title_en": "Classics & Mystery",
        "thumbnail_url": "/mock-media/poster/col-2.png",
        "item_ids": ["1002", "1003", "2002"],
    },
]

COLLECTIONS_BY_ID = {c["id"]: c for c in COLLECTIONS}

CATALOG = [
    {
        "videos_id": "1001",
        "title": "افق تاریک",
        "title_en": "Dark Horizon",
        "year": "2024",
        "imdb": "8.4",
        "is_movie": "1",
        "origin": "1",  # Foreign
        "dub": "T",
        "genre_ids": ["1", "3"],
        "genre": "اکشن، علمی-تخیلی",
        "country_ids": ["1"],
        "country": "آمریکا",
        "description": "داستان فضانوردانی که در مدار یک سیاره ناشناخته با سیگنالی مرموز روبه‌رو می‌شوند.",
        "categories": ["vige", "NewMovie"],
    },
    {
        "videos_id": "1002",
        "title": "شب‌های بارانی تهران",
        "title_en": "Rainy Nights in Tehran",
        "year": "2023",
        "imdb": "7.9",
        "is_movie": "1",
        "origin": "0",  # Iranian
        "dub": "B",
        "genre_ids": ["2", "5"],
        "genre": "درام، هیجان‌انگیز",
        "country_ids": ["2"],
        "country": "ایران",
        "description": "روایتی معمایی از یک خبرنگار در شب‌های بارانی پایتخت.",
        "categories": ["NewMovie", "Collection"],
    },
    {
        "videos_id": "1003",
        "title": "قطار نیمه‌شب",
        "title_en": "Midnight Express Archive",
        "year": "1998",
        "imdb": "8.1",
        "is_movie": "1",
        "origin": "1",
        "dub": "F",
        "genre_ids": ["2", "5"],
        "genre": "درام، هیجان‌انگیز",
        "country_ids": ["3"],
        "country": "بریتانیا",
        "description": "اثری کلاسیک درباره سفری پرماجرا در اروپا.",
        "categories": ["Nostalgy", "Collection"],
    },
    {
        "videos_id": "1004",
        "title": "سفرهای کمدی",
        "title_en": "Comedy Journeys",
        "year": "2022",
        "imdb": "7.2",
        "is_movie": "1",
        "origin": "0",
        "dub": "B",
        "genre_ids": ["4"],
        "genre": "کمدی",
        "country_ids": ["2"],
        "country": "ایران",
        "description": "کمدی خانوادگی درباره یک سفر نوروزی غیرمنتظره.",
        "categories": ["Collection"],
    },
    {
        "videos_id": "2001",
        "title": "مرزهای زمان",
        "title_en": "Edges of Time",
        "year": "2025",
        "imdb": "8.8",
        "is_movie": "0",
        "origin": "1",
        "dub": "T",
        "genre_ids": ["1", "3", "5"],
        "genre": "اکشن، علمی-تخیلی، هیجان‌انگیز",
        "country_ids": ["1"],
        "country": "آمریکا",
        "description": "سریالی درباره‌ی تیمی که شکاف‌های زمانی را ردیابی می‌کند.",
        "categories": ["vige", "updated_serie", "NewSerie"],
        "state_serie": "در حال پخش",
        "state_serie_code": "SerieInPlay",
    },
    {
        "videos_id": "2002",
        "title": "کوچه‌های قدیمی",
        "title_en": "Old Alleys",
        "year": "2024",
        "imdb": "8.0",
        "is_movie": "0",
        "origin": "0",
        "dub": "B",
        "genre_ids": ["2"],
        "genre": "درام",
        "country_ids": ["2"],
        "country": "ایران",
        "description": "درام اجتماعی در محله‌ای قدیمی با روابط میان‌نسلی.",
        "categories": ["updated_serie", "NewSerie"],
        "state_serie": "پایان‌یافته",
        "state_serie_code": "SerieEnd",
    },
    {
        "videos_id": "2003",
        "title": "سایه در سئول",
        "title_en": "Shadow in Seoul",
        "year": "2023",
        "imdb": "8.3",
        "is_movie": "0",
        "origin": "1",
        "dub": "F",
        "genre_ids": ["1", "5"],
        "genre": "اکشن، هیجان‌انگیز",
        "country_ids": ["4"],
        "country": "کره جنوبی",
        "description": "کارآگاهی جوان پرونده‌ای پیچیده را در خیابان‌های سئول دنبال می‌کند.",
        "categories": ["NewSerie", "Nostalgy"],
        "state_serie": "کنسل شده",
        "state_serie_code": "SerieKansel",
    },
]

CATALOG_BY_ID = {item["videos_id"]: item for item in CATALOG}


@dataclass
class SessionState:
    q1: int = 19
    q2: int = 63
    tx_size: int = 100
    night_mode: str = "0"
    lang: str = "Fa"
    logged_in: bool = False
    user_name: str = ""
    token: str = ""
    auth: str = "mock-auth-payload-0001"
    favorites: list[str] = field(default_factory=lambda: ["1001", "2001"])

    def expected_an(self) -> str:
        raw = f"{self.q2 + self.q1 + 101}".encode("utf-8")
        return hashlib.md5(raw).hexdigest()

    def rotate_tokens(self, rng: random.Random) -> None:
        self.q1 = rng.randint(10, 99)
        self.q2 = rng.randint(10, 99)
        self.tx_size += 1


class MockDelfanStore:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._rng = random.Random(2026)
        self._sessions: dict[str, SessionState] = {}

    def _session_key(self, user_name: str, token: str) -> str:
        if user_name:
            return user_name
        if token:
            return token
        return "__default__"

    def _get_or_create(self, key: str) -> SessionState:
        session = self._sessions.get(key)
        if session is None:
            session = SessionState()
            self._sessions[key] = session
        return session

    def handle_login_or_bootstrap(
        self,
        form: dict[str, str],
        base_url: str,
    ) -> dict[str, object]:
        user_name = form.get("user_name", "").strip()
        password = form.get("pass", "")
        token = form.get("token", "").strip()

        parsed = urllib.parse.urlparse(base_url)
        protocol = f"{parsed.scheme}://"
        dtile = parsed.hostname or "127.0.0.1"
        sim = f":{parsed.port}" if parsed.port else ""
        chart = ""

        with self._lock:
            key = self._session_key(user_name, token)
            session = self._get_or_create(key)
            session.rotate_tokens(self._rng)

            if password:
                if len(user_name) < 6 or password == "wrong":
                    info = {
                        "login": "F",
                        "auth": session.auth,
                        "user_name": user_name,
                        "token": "",
                        "name": "",
                        "stete_account": "F",
                        "tosal": "",
                        "langueg_title_movies": session.lang,
                        "unselected_genres": "",
                        "unselected_countryes": "",
                        "msg": "نام کاربری یا رمز عبور اشتباه است",
                    }
                else:
                    session.logged_in = True
                    session.user_name = user_name
                    session.token = f"mock-token-{user_name}-001"
                    info = self._build_info(session, login_flag="T", msg="ورود موفق")
            else:
                if user_name and token:
                    session.logged_in = True
                    session.user_name = user_name
                    session.token = token
                    info = self._build_info(session, login_flag="T", msg="نشست معتبر")
                else:
                    session.logged_in = False
                    session.user_name = ""
                    session.token = ""
                    info = {
                        "login": "F",
                        "auth": session.auth,
                        "user_name": "",
                        "token": "",
                        "name": "کاربر مهمان",
                        "stete_account": "F",
                        "tosal": "",
                        "langueg_title_movies": session.lang,
                        "unselected_genres": "",
                        "unselected_countryes": "",
                        "msg": "مهمان",
                    }

            return {
                "allow": "T",
                "forse": "TF",
                "protocol": protocol,
                "dtile": dtile,
                "sim": sim,
                "chart": chart,
                "q1": session.q1,
                "q2": session.q2,
                "tx_size": session.tx_size,
                "night_mode": session.night_mode,
                "infos": json.dumps([info], ensure_ascii=False),
            }

    def handle_refresh_acc(self, form: dict[str, str]) -> dict[str, object]:
        user_name = form.get("user_name", "").strip()
        token = form.get("token", "").strip()
        with self._lock:
            key = self._session_key(user_name, token)
            session = self._get_or_create(key)
            is_auth = bool(user_name and token) or session.logged_in
            info = self._build_info(
                session,
                login_flag="T" if is_auth else "F",
                msg="به‌روزرسانی انجام شد",
            )
            return {"infos": json.dumps([info], ensure_ascii=False)}

    def handle_set_language(self, form: dict[str, str]) -> list[dict[str, str]]:
        user_name = form.get("user_name", "").strip()
        token = form.get("token", "").strip()
        requested = form.get("langueg", "").strip()
        with self._lock:
            key = self._session_key(user_name, token)
            session = self._get_or_create(key)
            if requested:
                session.lang = requested
            else:
                session.lang = "EN" if session.lang.lower() == "fa" else "Fa"
            return [{"state": "T", "msg": "Updated"}]

    def handle_vp1(
        self,
        action: str,
        query: dict[str, list[str]],
        form: dict[str, str],
        base_url: str,
    ) -> dict[str, object]:
        user_name = form.get("user_name", "").strip()
        token = form.get("token", "").strip()
        an = form.get("an", "").strip()
        s_n = form.get("s_n", "").strip()

        with self._lock:
            key = self._session_key(user_name, token)
            session = self._get_or_create(key)

            if an != session.expected_an() or s_n != str(session.tx_size):
                return {
                    "state_all": "F",
                    "msg": "Invalid or stale rotating token (an/s_n)",
                }

            session.rotate_tokens(self._rng)
            lang = form.get("langueg", session.lang).strip() or session.lang

            if action == "vitrin":
                return self._build_vitrin(session, base_url, lang)
            if action == "movie_list":
                pageno = self._parse_page(query)
                return self._build_movie_list(session, form, base_url, lang, pageno)
            if action == "Filter_Option":
                return {
                    "state_all": "T",
                    "q1": session.q1,
                    "q2": session.q2,
                    "tx_size": session.tx_size,
                    "night_mode": session.night_mode,
                    "country": json.dumps(COUNTRIES, ensure_ascii=False),
                    "genre": json.dumps(GENRES, ensure_ascii=False),
                }
            if action == "filter_search":
                pageno = self._parse_page(query)
                return self._build_filter_search(session, form, base_url, lang, pageno)
            if action == "collection_show":
                pageno = self._parse_page(query)
                return self._build_collection_show(session, form, base_url, lang, pageno)
            if action == "detials":
                video_id = form.get("id", "1001").strip() or "1001"
                return self._build_details(session, video_id, base_url, lang)

            return {"state_all": "F", "msg": f"Unknown vp1 action: {action}"}

    def handle_favs(
        self,
        action: str,
        query: dict[str, list[str]],
        form: dict[str, str],
        base_url: str,
    ) -> list[dict[str, object]]:
        user_name = form.get("user_name", "").strip()
        token = form.get("token", "").strip()
        lang = form.get("langueg", "Fa").strip() or "Fa"
        video_id = form.get("id", "").strip()

        with self._lock:
            key = self._session_key(user_name, token)
            session = self._get_or_create(key)

            if action == "show":
                pageno = self._parse_page(query)
                if pageno > 1:
                    return []
                items: list[dict[str, object]] = []
                for fav_id in session.favorites:
                    item = CATALOG_BY_ID.get(fav_id)
                    if item is not None:
                        card = self._format_card(item, base_url, lang)
                        card["is_movie"] = item["is_movie"]
                        items.append(card)
                return items

            if action == "new":
                if video_id and video_id not in session.favorites:
                    session.favorites.append(video_id)
                return [{"state": "T", "msg": "Added to favorites"}]

            if action == "del":
                if video_id in session.favorites:
                    session.favorites.remove(video_id)
                return [{"state": "Del", "msg": "Removed from favorites"}]

            return [{"state": "F", "msg": f"Unknown favs action: {action}"}]

    def _build_info(
        self,
        session: SessionState,
        login_flag: str,
        msg: str,
    ) -> dict[str, str]:
        is_vip = "T" if login_flag == "T" else "F"
        return {
            "login": login_flag,
            "auth": session.auth,
            "user_name": session.user_name,
            "token": session.token,
            "name": "کاربر آزمایشی" if login_flag == "T" else "کاربر مهمان",
            "stete_account": is_vip,
            "tosal": "1406/12/29" if is_vip == "T" else "",
            "langueg_title_movies": session.lang,
            "unselected_genres": "",
            "unselected_countryes": "",
            "msg": msg,
        }

    def _format_card(
        self,
        item: dict[str, object],
        base_url: str,
        lang: str,
    ) -> dict[str, str]:
        is_en = lang.strip().lower() == "en"
        title = str(item["title_en"] if is_en else item["title"])
        vid = str(item["videos_id"])
        return {
            "videos_id": vid,
            "title": title,
            "thumbnail_url": f"{base_url}/mock-media/poster/{vid}.png",
            "year": str(item["year"]),
            "imdb": str(item["imdb"]),
        }

    def _build_vitrin(
        self,
        session: SessionState,
        base_url: str,
        lang: str,
    ) -> dict[str, object]:
        def cards_for(category: str) -> str:
            matched = [
                self._format_card(item, base_url, lang)
                for item in CATALOG
                if category in item["categories"]
            ]
            return json.dumps(matched, ensure_ascii=False)

        casts = [
            {
                "id": c["id"],
                "name": c["name"],
                "pic_url": f"{base_url}{c['pic_url']}",
                "action_user": c["action_user"],
            }
            for c in CASTS
        ]

        is_en = lang.strip().lower() == "en"
        collections = [
            {
                "id": col["id"],
                "title": str(col["title_en"] if is_en else col["title"]),
                "thumbnail_url": f"{base_url}{col['thumbnail_url']}",
            }
            for col in COLLECTIONS
        ]

        return {
            "state_all": "T",
            "q1": session.q1,
            "q2": session.q2,
            "tx_size": session.tx_size,
            "night_mode": session.night_mode,
            "updated_serie": cards_for("updated_serie"),
            "NewMovie": cards_for("NewMovie"),
            "NewSerie": cards_for("NewSerie"),
            "Nostalgy": cards_for("Nostalgy"),
            "vige": cards_for("vige"),
            "Collection": json.dumps(collections, ensure_ascii=False),
            "genre": json.dumps(GENRES, ensure_ascii=False),
            "country": json.dumps(COUNTRIES, ensure_ascii=False),
            "casts": json.dumps(casts, ensure_ascii=False),
            "mazamin": json.dumps(MAZAMIN, ensure_ascii=False),
            "banner_cnt": "1",
            "ads": json.dumps([], ensure_ascii=False),
            "home_msg": json.dumps(
                [
                    {
                        "id": "1",
                        "title": "سرور آزمایشی آفلاین",
                        "TitleTdst": "سرور آزمایشی آفلاین",
                        "tdst": "اتصال به mock-api با موفقیت برقرار شد.",
                        "msg": "اتصال به mock-api با موفقیت برقرار شد.",
                    }
                ],
                ensure_ascii=False,
            ),
        }

    def _build_movie_list(
        self,
        session: SessionState,
        form: dict[str, str],
        base_url: str,
        lang: str,
        pageno: int,
    ) -> dict[str, object]:
        is_movie = form.get("is_movie", "movie").strip()
        target_is_movie = "0" if is_movie == "serie" else "1"
        origin_filter = form.get("c", "2").strip()
        dub_filter = form.get("select_dub", "").strip()
        excluded_genres = {
            g.strip() for g in form.get("unselected_genres", "").split(",") if g.strip()
        }
        excluded_countries = {
            c.strip()
            for c in form.get("unselected_countryes", "").split(",")
            if c.strip()
        }

        filtered = []
        for item in CATALOG:
            if item["is_movie"] != target_is_movie:
                continue
            if origin_filter in {"0", "1"} and item["origin"] != origin_filter:
                continue
            if dub_filter in {"T", "F", "B"} and item["dub"] != dub_filter:
                continue
            if excluded_genres and set(item["genre_ids"]).issubset(excluded_genres):
                continue
            if excluded_countries and set(item["country_ids"]).issubset(excluded_countries):
                continue
            filtered.append(self._format_card(item, base_url, lang))

        page_size = 4
        start = (pageno - 1) * page_size
        page_items = filtered[start : start + page_size]

        payload: dict[str, object] = {
            "state_all": "T",
            "q1": session.q1,
            "q2": session.q2,
            "tx_size": session.tx_size,
            "night_mode": session.night_mode,
            "all": json.dumps(page_items, ensure_ascii=False),
        }
        if pageno == 1:
            payload["country"] = json.dumps(COUNTRIES, ensure_ascii=False)
            payload["genre"] = json.dumps(GENRES, ensure_ascii=False)
        return payload

    def _build_filter_search(
        self,
        session: SessionState,
        form: dict[str, str],
        base_url: str,
        lang: str,
        pageno: int,
    ) -> dict[str, object]:
        query_text = form.get("search_text", "").strip().lower()
        exact = form.get("StateCheckSearchDagig", "F").strip() == "T"
        media_type = form.get("type", "").strip()
        dub_filter = form.get("dub", "").strip()
        genre_filter = form.get("genre", "").strip()
        country_filter = form.get("country", "").strip()
        state_serie_filter = form.get("StateSerie", "").strip()
        imdb_min = self._safe_float(form.get("imdb", ""))
        year_from = self._safe_int(form.get("year_from", ""))
        year_to = self._safe_int(form.get("year_to", ""))

        dub_map = {"T": "T", "dub": "T", "F": "F", "sub": "F", "B": "B", "nosub": "B"}
        normalized_dub = dub_map.get(dub_filter, "")
        genre_tokens = {g.strip() for g in genre_filter.split(",") if g.strip()}
        country_tokens = {c.strip() for c in country_filter.split(",") if c.strip()}

        matched_raw: list[dict[str, object]] = []
        for item in CATALOG:
            if media_type == "movie" and item["is_movie"] != "1":
                continue
            if media_type == "serie" and item["is_movie"] != "0":
                continue
            if normalized_dub and item["dub"] != normalized_dub:
                continue
            if genre_tokens:
                if not (genre_tokens & set(item["genre_ids"])) and not any(
                    tok in str(item["genre"]) for tok in genre_tokens
                ):
                    continue
            if country_tokens:
                if not (country_tokens & set(item["country_ids"])) and not any(
                    tok in str(item["country"]) for tok in country_tokens
                ):
                    continue
            if state_serie_filter and state_serie_filter != "all":
                if item.get("state_serie_code") != state_serie_filter:
                    continue
            if imdb_min is not None and float(item["imdb"]) < imdb_min:
                continue
            item_year = int(item["year"])
            if year_from is not None and item_year < year_from:
                continue
            if year_to is not None and item_year > year_to:
                continue
            if query_text:
                fa_title = str(item["title"]).lower()
                en_title = str(item["title_en"]).lower()
                if exact:
                    if query_text not in {fa_title, en_title}:
                        continue
                elif query_text not in fa_title and query_text not in en_title:
                    continue
            matched_raw.append(item)

        sort_by = form.get("sort_by", "").strip()
        if sort_by in {"imdb", "ImdbLager"}:
            matched_raw.sort(key=lambda x: float(str(x["imdb"])), reverse=True)
        elif sort_by == "ImdbSmall":
            matched_raw.sort(key=lambda x: float(str(x["imdb"])))
        elif sort_by in {"year", "YearNew"}:
            matched_raw.sort(key=lambda x: int(str(x["year"])), reverse=True)
        elif sort_by == "YearOld":
            matched_raw.sort(key=lambda x: int(str(x["year"])))
        elif sort_by == "NewMovie":
            matched_raw.sort(key=lambda x: int(str(x["videos_id"])), reverse=True)
        elif sort_by == "OldMovie":
            matched_raw.sort(key=lambda x: int(str(x["videos_id"])))

        matches = [self._format_card(item, base_url, lang) for item in matched_raw]
        page_size = 4
        start = (pageno - 1) * page_size
        page_items = matches[start : start + page_size]
        is_end = "T" if start + page_size >= len(matches) else "F"

        return {
            "state_all": "T",
            "q1": session.q1,
            "q2": session.q2,
            "tx_size": session.tx_size,
            "night_mode": session.night_mode,
            "is_end": is_end,
            "all": json.dumps(page_items, ensure_ascii=False),
        }

    def _build_collection_show(
        self,
        session: SessionState,
        form: dict[str, str],
        base_url: str,
        lang: str,
        pageno: int,
    ) -> dict[str, object]:
        collection_id = form.get("video_id", "").strip()
        col = COLLECTIONS_BY_ID.get(collection_id)
        item_ids = col["item_ids"] if col is not None else []
        matched = [
            self._format_card(CATALOG_BY_ID[vid], base_url, lang)
            for vid in item_ids
            if vid in CATALOG_BY_ID
        ]
        page_size = 4
        start = (pageno - 1) * page_size
        page_items = matched[start : start + page_size]
        return {
            "state_all": "T",
            "q1": session.q1,
            "q2": session.q2,
            "tx_size": session.tx_size,
            "night_mode": session.night_mode,
            "list": json.dumps(page_items, ensure_ascii=False),
        }

    def _build_details(
        self,
        session: SessionState,
        video_id: str,
        base_url: str,
        lang: str,
    ) -> dict[str, object]:
        item = CATALOG_BY_ID.get(video_id, CATALOG[0])
        vid = str(item["videos_id"])
        is_en = lang.strip().lower() == "en"
        title = str(item["title_en"] if is_en else item["title"])
        sub_fa = f"{base_url}/mock-media/subtitles/{vid}-fa.srt"
        sub_en = f"{base_url}/mock-media/subtitles/{vid}-en.srt"

        subtitles = [
            {"title": "فارسی (آزمایشی)", "link": sub_fa},
            {"title": "English (Mock)", "link": sub_en},
        ]

        if item["is_movie"] == "1":
            download_link: object = [
                {
                    "id": f"{vid}-1080-tft",
                    "name": "1080p Full HD (رایگان - بازنویسی CDN)",
                    "link": f"https://origin.mock.local/vod/{vid}/1080p.mp4",
                    "subtitle": sub_fa,
                    "video_size": "1.8 GB",
                    "end": "?token=mock",
                    "BtnPlayOnline": "TFT",
                    "BtnPlayVlc": "TFT",
                    "BtnPlayMx": "TFT",
                },
                {
                    "id": f"{vid}-720-ttt",
                    "name": "720p HD (ویژه اشتراک VIP)",
                    "link": f"https://origin.mock.local/vod/{vid}/720p-vip.mp4",
                    "subtitle": "",
                    "video_size": "950 MB",
                    "end": "?vip=1",
                    "BtnPlayOnline": "TTT",
                    "BtnPlayVlc": "TTT",
                    "BtnPlayMx": "TTT",
                },
                {
                    "id": f"{vid}-480-tff",
                    "name": "480p SD (پخش مستقیم بدون CDN)",
                    "link": f"{base_url}/mock-media/sample.mp4",
                    "subtitle": sub_en,
                    "video_size": "480 MB",
                    "end": "",
                    "BtnPlayOnline": "TFF",
                    "BtnPlayVlc": "TFF",
                    "BtnPlayMx": "TFF",
                },
                {
                    "id": f"{vid}-4k-ftt",
                    "name": "2160p UHD (غیرفعال موقت)",
                    "link": f"https://origin.mock.local/vod/{vid}/2160p.mp4",
                    "subtitle": "",
                    "video_size": "4.2 GB",
                    "end": "",
                    "BtnPlayOnline": "FTT",
                    "BtnPlayVlc": "FTT",
                    "BtnPlayMx": "FTT",
                },
            ]
        else:
            season_1_links = [
                {
                    "id": f"{vid}-s1e1",
                    "name": "قسمت ۱ - 1080p (TFT)",
                    "link": f"https://origin.mock.local/series/{vid}/s01e01.mp4",
                    "subtitle": sub_fa,
                    "video_size": "650 MB",
                    "end": "?ep=1",
                    "BtnPlayOnline": "TFT",
                    "BtnPlayVlc": "TFT",
                    "BtnPlayMx": "TFT",
                },
                {
                    "id": f"{vid}-s1e2",
                    "name": "قسمت ۲ - 1080p VIP (TTT)",
                    "link": f"https://origin.mock.local/series/{vid}/s01e02.mp4",
                    "subtitle": "",
                    "video_size": "680 MB",
                    "end": "?ep=2",
                    "BtnPlayOnline": "TTT",
                    "BtnPlayVlc": "TTT",
                    "BtnPlayMx": "TTT",
                },
                {
                    "id": f"{vid}-s1e3",
                    "name": "قسمت ۳ - 720p مستقیم (TFF)",
                    "link": f"{base_url}/mock-media/s01e03.mp4",
                    "subtitle": sub_en,
                    "video_size": "410 MB",
                    "end": "",
                    "BtnPlayOnline": "TFF",
                    "BtnPlayVlc": "TFF",
                    "BtnPlayMx": "TFF",
                },
                {
                    "id": f"{vid}-s1e4",
                    "name": "قسمت ۴ - غیرفعال (FTT)",
                    "link": f"https://origin.mock.local/series/{vid}/s01e04.mp4",
                    "subtitle": "",
                    "video_size": "420 MB",
                    "end": "",
                    "BtnPlayOnline": "FTT",
                    "BtnPlayVlc": "FTT",
                    "BtnPlayMx": "FTT",
                },
            ]
            season_2_links = [
                {
                    "id": f"{vid}-s2e1",
                    "name": "قسمت ۱ - 1080p (TFT)",
                    "link": f"https://origin.mock.local/series/{vid}/s02e01.mp4",
                    "subtitle": sub_fa,
                    "video_size": "700 MB",
                    "end": "?s=2&ep=1",
                    "BtnPlayOnline": "TFT",
                    "BtnPlayVlc": "TFT",
                    "BtnPlayMx": "TFT",
                },
            ]
            download_link = [
                {
                    "session_title": "فصل اول",
                    "links": json.dumps(season_1_links, ensure_ascii=False),
                },
                {
                    "session_title": "فصل دوم",
                    "links": json.dumps(season_2_links, ensure_ascii=False),
                },
            ]

        related = [
            self._format_card(other, base_url, lang)
            for other in CATALOG
            if other["videos_id"] != vid
        ][:4]

        detail_obj = {
            "id": vid,
            "title": title,
            "year": item["year"],
            "imdb_rating": item["imdb"],
            "genre": item["genre"],
            "country": item["country"],
            "description": item["description"],
            "thumbnail_url": f"{base_url}/mock-media/poster/{vid}.png",
            "trailer_url": f"{base_url}/mock-media/trailer-{vid}.mp4",
            "is_movie": item["is_movie"],
            "state_serie": item.get("state_serie", ""),
            "IsMultiSession": "T" if item["is_movie"] == "0" else "F",
            "fav": "T" if vid in session.favorites else "F",
            "subtitles": json.dumps(subtitles, ensure_ascii=False),
            "download_link": json.dumps(download_link, ensure_ascii=False),
            "related_movie": json.dumps(related, ensure_ascii=False),
            "htt": "https://",
            "video_sizer": "cdn.mock.local",
            "search_play": "/edge/",
            "ply": "stream/",
            "have_hd": "hd/",
        }

        casts = [
            {
                "id": c["id"],
                "name": c["name"],
                "pic_url": f"{base_url}{c['pic_url']}",
                "action_user": c["action_user"],
            }
            for c in CASTS
        ]

        return {
            "state_all": "T",
            "q1": session.q1,
            "q2": session.q2,
            "tx_size": session.tx_size,
            "night_mode": session.night_mode,
            "detiles": json.dumps([detail_obj], ensure_ascii=False),
            "casts": json.dumps(casts, ensure_ascii=False),
            "collection": json.dumps(related[:2], ensure_ascii=False),
            "comments": json.dumps([], ensure_ascii=False),
        }

    @staticmethod
    def _parse_page(query: dict[str, list[str]]) -> int:
        raw = query.get("pageno", ["1"])[0]
        try:
            page = int(raw)
        except ValueError:
            return 1
        return max(1, page)

    @staticmethod
    def _safe_float(raw: str) -> float | None:
        raw = raw.strip()
        if not raw:
            return None
        try:
            return float(raw)
        except ValueError:
            return None

    @staticmethod
    def _safe_int(raw: str) -> int | None:
        raw = raw.strip()
        if not raw:
            return None
        try:
            return int(raw)
        except ValueError:
            return None


class MockDelfanHandler(BaseHTTPRequestHandler):
    store: MockDelfanStore = MockDelfanStore()
    server_version = "DelfanMockAPI/1.1"

    def log_message(self, format: str, *args: object) -> None:
        # Log route summaries without printing request bodies/tokens.
        super().log_message(format, *args)

    def _base_url(self) -> str:
        host_header = self.headers.get("Host", "").strip()
        if host_header and HOST_SANITIZE_RE.match(host_header):
            return f"http://{host_header}"
        return "http://127.0.0.1:8080"

    def _send_bytes(
        self,
        status: int,
        content_type: str,
        payload: bytes,
        extra_headers: dict[str, str] | None = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Cache-Control", "no-store")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(payload)

    def _send_json(
        self,
        status: int,
        data: object,
        include_charset: bool = False,
    ) -> None:
        raw = json.dumps(data, ensure_ascii=False).encode("utf-8")
        ctype = "application/json; charset=utf-8" if include_charset else "application/json"
        self._send_bytes(status, ctype, raw)

    def do_GET(self) -> None:  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)

        if parsed.path == "/health":
            self._send_json(200, {"ok": True}, include_charset=True)
            return

        if parsed.path == "/list":
            body = f"{self._base_url()}\n".encode("utf-8")
            self._send_bytes(200, "text/plain; charset=utf-8", body)
            return

        if parsed.path.startswith("/mock-media/subtitles/") and parsed.path.endswith(".srt"):
            srt_content = (
                "1\n"
                "00:00:01,000 --> 00:00:04,500\n"
                "زیرنویس آزمایشی سرور آفلاین دلفان\n\n"
                "2\n"
                "00:00:05,000 --> 00:00:09,000\n"
                "Delfan Linux offline mock subtitle track\n"
            ).encode("utf-8")
            self._send_bytes(200, "text/plain; charset=utf-8", srt_content)
            return

        if parsed.path.startswith("/mock-media/poster/") and (
            parsed.path.endswith(".png") or parsed.path.endswith(".svg")
        ):
            label = os.path.basename(parsed.path).rsplit(".", 1)[0]
            safe_label = re.sub(r"[^a-zA-Z0-9_-]", "", label) or "poster"
            png_bytes = make_mock_poster_png(safe_label)
            self._send_bytes(200, "image/png", png_bytes)
            return

        if parsed.path.startswith("/mock-media/") and parsed.path.endswith(".mp4"):
            self._send_bytes(
                200,
                "video/mp4",
                MOCK_MP4_STUB,
                extra_headers={"Accept-Ranges": "bytes"},
            )
            return

        self._send_json(404, {"error": "Not found"}, include_charset=True)

    def do_POST(self) -> None:  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)
        query = urllib.parse.parse_qs(parsed.query)
        action = query.get("action", [""])[0]

        length_header = self.headers.get("Content-Length", "0")
        try:
            content_length = max(0, min(int(length_header), 1024 * 1024))
        except ValueError:
            self._send_json(400, {"error": "Invalid Content-Length"}, include_charset=True)
            return

        raw_body = self.rfile.read(content_length) if content_length > 0 else b""
        decoded_body = raw_body.decode("utf-8", errors="replace")
        parsed_form = urllib.parse.parse_qs(decoded_body, keep_blank_values=True)
        form = {k: v[0] if v else "" for k, v in parsed_form.items()}
        base_url = self._base_url()

        if parsed.path == "/app-plus/users.php":
            if action == "login":
                self._send_json(200, self.store.handle_login_or_bootstrap(form, base_url))
                return
            if action == "refresh_acc":
                self._send_json(200, self.store.handle_refresh_acc(form))
                return
            if action == "SetLanguegTitleMovies":
                self._send_json(200, self.store.handle_set_language(form))
                return

        if parsed.path == "/app-plus/vp1.php":
            if action in {
                "vitrin",
                "movie_list",
                "Filter_Option",
                "filter_search",
                "collection_show",
                "detials",
            }:
                self._send_json(200, self.store.handle_vp1(action, query, form, base_url))
                return

        if parsed.path == "/app-plus/favs.php":
            if action in {"show", "new", "del"}:
                self._send_json(200, self.store.handle_favs(action, query, form, base_url))
                return

        self._send_json(404, {"state_all": "F", "msg": "Unknown endpoint"})


def main() -> None:
    host = os.environ.get("MOCK_API_HOST", "0.0.0.0")
    port = int(os.environ.get("MOCK_API_PORT", "8080"))
    server = ThreadingHTTPServer((host, port), MockDelfanHandler)
    print(f"Delfan mock API listening on http://{host}:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
