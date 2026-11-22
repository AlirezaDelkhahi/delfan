from __future__ import annotations

import hashlib
import json
import os
import stat
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import requests

import cli
import client
import player


class FakeResponse:
    def __init__(
        self,
        body: bytes | str | dict,
        status_code: int = 200,
    ) -> None:
        if isinstance(body, dict):
            self.content = json.dumps(body, ensure_ascii=False).encode("utf-8")
        elif isinstance(body, str):
            self.content = body.encode("utf-8")
        else:
            self.content = body
        self.status_code = status_code

    def raise_for_status(self) -> None:
        if self.status_code >= 400:
            raise requests.HTTPError(f"HTTP {self.status_code}")


class FakeSession:
    """Queue-based fake requests.Session recording all calls."""

    def __init__(self, responses: list[FakeResponse | Exception]) -> None:
        self._responses = list(responses)
        self.calls: list[dict] = []

    def _next(self) -> FakeResponse:
        if not self._responses:
            raise AssertionError("Unexpected HTTP call with no queued response")
        item = self._responses.pop(0)
        if isinstance(item, Exception):
            raise item
        return item

    def post(self, url: str, data: dict | None = None, timeout: int | float | None = None) -> FakeResponse:
        self.calls.append({"method": "POST", "url": url, "data": dict(data or {}), "timeout": timeout})
        return self._next()

    def get(self, url: str, timeout: int | float | None = None) -> FakeResponse:
        self.calls.append({"method": "GET", "url": url, "timeout": timeout})
        return self._next()


class TestProtocolHelpers(unittest.TestCase):
    def test_constants_match_spec(self) -> None:
        self.assertEqual(client.DEFAULT_BASE_URL, "http://googfilmazappfordownfilmmedis.xyz")
        self.assertEqual(
            client.GITHUB_FALLBACK_URL,
            "https://raw.githubusercontent.com/fj2016/delfa/main/list",
        )
        self.assertEqual(client.API_KEY, "pwep5d4sdoe0ewsosa7d563d")
        self.assertEqual(client.APP_VERSION_SALT, "c215sfxd545fgs")
        self.assertEqual(client.APP_VERSION, "2")
        self.assertEqual(client.VERSION_SP, "ورژن 2")
        self.assertEqual(client.APP_NAME, "Delfan")
        self.assertEqual(
            client.DEFAULT_CONFIG_PATH,
            Path.home() / ".config" / "delfan-linux" / "config.json",
        )

    def test_build_endpoint_url(self) -> None:
        self.assertEqual(
            client.build_endpoint_url("http://example.com/", "users", "login"),
            "http://example.com/app-plus/users.php?key=pwep5d4sdoe0ewsosa7d563d&action=login",
        )
        self.assertEqual(
            client.build_endpoint_url("https://host.tld", "vp1", "detials", api_key="customkey"),
            "https://host.tld/app-plus/vp1.php?key=customkey&action=detials",
        )

    def test_md5_hex_and_compute_an_hash(self) -> None:
        self.assertEqual(
            client.md5_hex("hello"),
            hashlib.md5(b"hello").hexdigest(),
        )
        expected = hashlib.md5(str(200 + 50 + 101).encode("utf-8")).hexdigest()
        self.assertEqual(client.compute_an_hash("50", "200"), expected)
        self.assertEqual(len(client.compute_an_hash("50", "200")), 32)
        self.assertEqual(client.compute_an_hash("50", "200"), client.compute_an_hash("50", "200").lower())

    def test_build_body_exact_formula(self) -> None:
        auth = "AUTH_TOKEN_ABC"
        rand_int = 42
        timestamp = "Sun Nov 22 10:47:50 UTC 2026"
        expected = (
            hashlib.md5(b"42cotation").hexdigest()
            + "AUTH_TOKEN_ABCfdaa94a151e2c5d474a290e8"
            + "AUTH_TOKEN_ABC"
            + "y87mdjsodon"
            + "c215sfxd545fgs"
            + hashlib.md5(f"{timestamp}cotation".encode("utf-8")).hexdigest()
        )
        self.assertEqual(client.build_body(auth, rand_int=rand_int, timestamp=timestamp), expected)


class TestCdnRewrite(unittest.TestCase):
    def setUp(self) -> None:
        self.parts = client.CdnRewriteParts(
            htt="https://",
            video_sizer="cdn1.",
            search_play="delfan",
            ply=".xyz",
            have_hd="/stream/",
        )

    def test_rewrite_cdn_url_normal_with_query_params(self) -> None:
        original = "http://old.host.test/movies/2026/sample.mp4?token=abc&s=mpp"
        rewritten = client.rewrite_cdn_url(original, self.parts)
        self.assertEqual(
            rewritten,
            "https://cdn1.delfan.xyz/stream/movies/2026/sample.mp4?token=abc&s=mpp",
        )

    def test_rewrite_cdn_url_trailing_slashes_match_java_split(self) -> None:
        original = "http://old.host.test/movies/2026/sample.mp4///"
        rewritten = client.rewrite_cdn_url(original, self.parts)
        self.assertEqual(
            rewritten,
            "https://cdn1.delfan.xyz/stream/movies/2026/sample.mp4",
        )

    def test_rewrite_cdn_url_empty_htt_returns_original(self) -> None:
        original = "http://old.host.test/movies/sample.mp4"
        parts = client.CdnRewriteParts(htt="", video_sizer="cdn.", search_play="x")
        self.assertEqual(client.rewrite_cdn_url(original, parts), original)

    def test_rewrite_cdn_url_short_url_returns_original(self) -> None:
        self.assertEqual(client.rewrite_cdn_url("http://a/b", self.parts), "http://a/b")
        self.assertEqual(client.rewrite_cdn_url("short", self.parts), "short")
        self.assertEqual(client.rewrite_cdn_url("", self.parts), "")

    def test_rewrite_cdn_url_fewer_than_four_segments_returns_original(self) -> None:
        no_path = "http://example.com"
        root_slash = "http://example.com/"
        self.assertEqual(client.rewrite_cdn_url(no_path, self.parts), no_path)
        self.assertEqual(client.rewrite_cdn_url(root_slash, self.parts), root_slash)

    def test_resolve_play_url_flags_for_mpp_and_vcp(self) -> None:
        link_tft = client.MediaLink(
            id="1",
            name="1080p",
            link="http://old.host/v/film.mp4",
            end="?k=123",
            btn_play_online="TFT",
            btn_play_vlc="TFF",
        )
        link_ttt = client.MediaLink(
            id="2",
            name="720p",
            link="http://old.host/v/film720.mp4",
            end="?k=456",
            btn_play_online="TTF",
            btn_play_vlc="TTT",
        )

        self.assertEqual(
            client.resolve_play_url(link_tft, self.parts, mode="mpp"),
            "https://cdn1.delfan.xyz/stream/v/film.mp4?k=123&s=mpp",
        )
        self.assertEqual(
            client.resolve_play_url(link_tft, self.parts, mode="vcp"),
            "http://old.host/v/film.mp4",
        )
        self.assertEqual(
            client.resolve_play_url(link_ttt, self.parts, mode="mpp"),
            "http://old.host/v/film720.mp4",
        )
        self.assertEqual(
            client.resolve_play_url(link_ttt, self.parts, mode="vcp"),
            "https://cdn1.delfan.xyz/stream/v/film720.mp4?k=456&s=vcp",
        )
        self.assertEqual(
            client.resolve_play_url(link_ttt, self.parts, mode="mpp", force_rewrite=True),
            "https://cdn1.delfan.xyz/stream/v/film720.mp4?k=456&s=mpp",
        )
        with self.assertRaises(ValueError):
            client.resolve_play_url(link_tft, self.parts, mode="invalid")

    def test_resolve_play_url_rejects_empty_link_and_disabled_flags(self) -> None:
        empty_link = client.MediaLink(
            id="3",
            name="Broken",
            link="   ",
            btn_play_online="TFT",
            btn_play_vlc="TFT",
        )
        with self.assertRaises(client.DelfanAPIError):
            client.resolve_play_url(empty_link, self.parts, mode="mpp")
        with self.assertRaises(client.DelfanAPIError):
            client.resolve_play_url(empty_link, self.parts, mode="mpp", force_rewrite=True)

        for disabled_flag in ("FFF", "FFT", "FTF", "FTT"):
            link = client.MediaLink(
                id="4",
                name="Disabled",
                link="http://old.host/v/film.mp4",
                end="?k=1",
                btn_play_online=disabled_flag,
                btn_play_vlc=disabled_flag,
            )
            with self.assertRaises(client.DelfanAPIError):
                client.resolve_play_url(link, self.parts, mode="mpp")
            with self.assertRaises(client.DelfanAPIError):
                client.resolve_play_url(link, self.parts, mode="vcp")
            # force_rewrite=True bypasses disabled flag check
            self.assertEqual(
                client.resolve_play_url(link, self.parts, mode="mpp", force_rewrite=True),
                "https://cdn1.delfan.xyz/stream/v/film.mp4?k=1&s=mpp",
            )


class TestConfigPersistence(unittest.TestCase):
    def test_load_config_auto_generates_android_id_and_sets_permissions(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "nested" / "delfan-linux" / "config.json"
            cfg = client.load_config(cfg_path)

            self.assertEqual(len(cfg.android_id), 16)
            int(cfg.android_id, 16)  # valid hex
            self.assertEqual(cfg.base_url, client.DEFAULT_BASE_URL)
            self.assertEqual(cfg.user_name, "")
            self.assertEqual(cfg.token, "")

            self.assertTrue(cfg_path.exists())
            dir_mode = stat.S_IMODE(cfg_path.parent.stat().st_mode)
            file_mode = stat.S_IMODE(cfg_path.stat().st_mode)
            self.assertEqual(dir_mode, 0o700)
            self.assertEqual(file_mode, 0o600)

            reloaded = client.load_config(cfg_path)
            self.assertEqual(reloaded.android_id, cfg.android_id)

    def test_save_and_load_roundtrip_atomic_and_redacted_repr(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "delfan-linux" / "config.json"
            cfg = client.DelfanConfig(
                android_id="0123456789abcdef",
                user_name="09123456789",
                token="super_secret_token_987654",
                base_url="https://custom.example.org",
            )
            client.save_config(cfg, cfg_path)

            # Verify no leftover temp files in directory
            entries = [p.name for p in cfg_path.parent.iterdir()]
            self.assertEqual(entries, ["config.json"])
            self.assertEqual(stat.S_IMODE(cfg_path.stat().st_mode), 0o600)

            loaded = client.load_config(cfg_path)
            self.assertEqual(loaded, cfg)
            self.assertNotIn("super_secret_token_987654", repr(loaded))


class TestBootstrapAndFallback(unittest.TestCase):
    def _bootstrap_payload(self, **overrides: object) -> dict:
        info = {
            "auth": "RAW_AUTH_123",
            "login": "T",
            "user_name": "09123456789",
            "token": "tok_1234567890abcdef",
            "name": "علی",
            "stete_account": "T",
            "tosal": "1405/12/29",
            "langueg_title_movies": "fa",
            "unselected_genres": "1,2",
            "unselected_countryes": "3",
        }
        if "info_overrides" in overrides:
            info.update(overrides.pop("info_overrides"))  # type: ignore[arg-type]
        payload: dict = {
            "infos": json.dumps([info], ensure_ascii=False),
            "q1": "12",
            "q2": "34",
            "night_mode": "us_val",
            "tx_size": "sn_val",
            "forse": "FF",
            "allow": "T",
        }
        payload.update(overrides)
        return payload

    def test_bootstrap_active_url_parses_state_and_persists_credentials(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            fake_http = FakeSession([FakeResponse(self._bootstrap_payload())])
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)

            session_info = delfan.bootstrap()

            self.assertTrue(session_info.logged_in)
            self.assertEqual(session_info.user_name, "09123456789")
            self.assertEqual(session_info.name, "علی")
            self.assertEqual(session_info.stete_account, "T")
            self.assertEqual(session_info.tosal, "1405/12/29")
            self.assertEqual(delfan.langueg, "fa")
            self.assertEqual(delfan.u_s, "us_val")
            self.assertEqual(delfan.s_n, "sn_val")
            self.assertEqual(delfan.an, client.compute_an_hash("12", "34"))
            self.assertIn("RAW_AUTH_123fdaa94a151e2c5d474a290e8RAW_AUTH_123", delfan.body)

            # Verify exact form payload
            self.assertEqual(len(fake_http.calls), 1)
            call = fake_http.calls[0]
            self.assertEqual(
                call["url"],
                f"{client.DEFAULT_BASE_URL}/app-plus/users.php?key={client.API_KEY}&action=login",
            )
            self.assertEqual(call["data"]["app_verion"], "2")
            self.assertEqual(call["data"]["version_sp"], "ورژن 2")
            self.assertEqual(call["data"]["is_tv"], "No")
            self.assertEqual(call["data"]["apname"], "Delfan")
            self.assertEqual(call["data"]["android_id"], delfan.config.android_id)

            # Persisted credentials
            reloaded = client.load_config(cfg_path)
            self.assertEqual(reloaded.user_name, "09123456789")
            self.assertEqual(reloaded.token, "tok_1234567890abcdef")

    def test_bootstrap_falls_back_to_default_base_url_before_github(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            client.save_config(
                client.DelfanConfig(
                    android_id="abcdef0123456789",
                    base_url="http://dead-mirror.example.com",
                ),
                cfg_path,
            )
            fake_http = FakeSession(
                [
                    requests.ConnectionError("mirror down"),
                    FakeResponse(self._bootstrap_payload()),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
            session_info = delfan.bootstrap()

            self.assertTrue(session_info.logged_in)
            self.assertEqual(len(fake_http.calls), 2)
            self.assertTrue(fake_http.calls[0]["url"].startswith("http://dead-mirror.example.com/"))
            self.assertTrue(fake_http.calls[1]["url"].startswith(client.DEFAULT_BASE_URL))
            self.assertEqual(delfan.base_url, client.DEFAULT_BASE_URL)

    def test_bootstrap_github_fallback_strips_whitespace_validates_and_persists(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            client.save_config(
                client.DelfanConfig(
                    android_id="abcdef0123456789",
                    base_url="http://dead-mirror.example.com",
                ),
                cfg_path,
            )
            fake_http = FakeSession(
                [
                    requests.ConnectionError("mirror down"),
                    requests.Timeout("default down"),
                    FakeResponse("  https://new-domain.example.net \r\n "),
                    FakeResponse(self._bootstrap_payload()),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
            session_info = delfan.bootstrap()

            self.assertTrue(session_info.logged_in)
            self.assertEqual(fake_http.calls[2]["method"], "GET")
            self.assertEqual(fake_http.calls[2]["url"], client.GITHUB_FALLBACK_URL)
            self.assertTrue(fake_http.calls[3]["url"].startswith("https://new-domain.example.net/"))
            self.assertEqual(delfan.base_url, "https://new-domain.example.net")
            self.assertEqual(client.load_config(cfg_path).base_url, "https://new-domain.example.net")

    def test_bootstrap_github_fallback_rejects_invalid_url(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            fake_http = FakeSession(
                [
                    requests.ConnectionError("default down"),
                    FakeResponse("ftp://not-http.example.com\n"),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
            with self.assertRaises(client.DelfanNetworkError):
                delfan.bootstrap()

    def test_bootstrap_forse_tt_persists_and_tf_runtime_only(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            # TT should persist
            fake_http_tt = FakeSession(
                [
                    FakeResponse(
                        self._bootstrap_payload(
                            forse="TT",
                            protocol="https://",
                            dtile="forced",
                            sim="-host",
                            chart=".example.org",
                        )
                    )
                ]
            )
            delfan_tt = client.DelfanClient(config_path=cfg_path, session=fake_http_tt)
            delfan_tt.bootstrap()
            self.assertEqual(delfan_tt.base_url, "https://forced-host.example.org")
            self.assertEqual(client.load_config(cfg_path).base_url, "https://forced-host.example.org")

            # TF should update runtime base_url only, NOT config file
            fake_http_tf = FakeSession(
                [
                    FakeResponse(
                        self._bootstrap_payload(
                            forse="TF",
                            protocol="https://",
                            dtile="temp",
                            sim="-host",
                            chart=".example.org",
                        )
                    )
                ]
            )
            delfan_tf = client.DelfanClient(config_path=cfg_path, session=fake_http_tf)
            delfan_tf.bootstrap()
            self.assertEqual(delfan_tf.base_url, "https://temp-host.example.org")
            self.assertEqual(client.load_config(cfg_path).base_url, "https://forced-host.example.org")

    def test_bootstrap_allow_not_t_raises_vpn_error_and_persists_forse_tt(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"

            # allow="T" with integer q1/q2 succeeds normally
            fake_ok = FakeSession([FakeResponse(self._bootstrap_payload(allow="T", q1=63, q2=19))])
            delfan_ok = client.DelfanClient(config_path=cfg_path, session=fake_ok)
            session_ok = delfan_ok.bootstrap()
            self.assertTrue(session_ok.logged_in)
            self.assertEqual(delfan_ok.q1, "63")
            self.assertEqual(delfan_ok.q2, "19")
            self.assertEqual(delfan_ok.an, client.compute_an_hash(63, 19))

            # Minimal payload without "allow" key succeeds normally
            minimal_payload = self._bootstrap_payload()
            minimal_payload.pop("allow")
            fake_minimal = FakeSession([FakeResponse(minimal_payload)])
            delfan_min = client.DelfanClient(config_path=cfg_path, session=fake_minimal)
            self.assertTrue(delfan_min.bootstrap().logged_in)

            # allow="F" raises DelfanAPIError mentioning allow=F and VPN
            fake_f = FakeSession([FakeResponse(self._bootstrap_payload(allow="F"))])
            delfan_f = client.DelfanClient(config_path=cfg_path, session=fake_f)
            with self.assertRaisesRegex(client.DelfanAPIError, r"allow=F.*VPN"):
                delfan_f.bootstrap()

            # allow="" raises DelfanAPIError mentioning allow= and VPN
            fake_empty = FakeSession([FakeResponse(self._bootstrap_payload(allow=""))])
            delfan_empty = client.DelfanClient(config_path=cfg_path, session=fake_empty)
            with self.assertRaisesRegex(client.DelfanAPIError, r"allow=\).*VPN"):
                delfan_empty.bootstrap()

            # When both forse="TT" and allow="F" are returned, forced base_url must still persist
            fake_http_forse = FakeSession(
                [
                    FakeResponse(
                        self._bootstrap_payload(
                            allow="F",
                            forse="TT",
                            protocol="https://",
                            dtile="new",
                            sim="-mirror",
                            chart=".example.org",
                        )
                    )
                ]
            )
            delfan2 = client.DelfanClient(config_path=cfg_path, session=fake_http_forse)
            with self.assertRaisesRegex(client.DelfanAPIError, r"allow=F.*VPN"):
                delfan2.bootstrap()
            self.assertEqual(delfan2.base_url, "https://new-mirror.example.org")
            self.assertEqual(client.load_config(cfg_path).base_url, "https://new-mirror.example.org")

    def test_bootstrap_broken_github_fallback_does_not_persist_base_url(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            client.save_config(
                client.DelfanConfig(
                    android_id="abcdef0123456789",
                    base_url="https://original-saved.example.org",
                ),
                cfg_path,
            )
            fake_http = FakeSession(
                [
                    requests.ConnectionError("active down"),
                    requests.ConnectionError("default down"),
                    FakeResponse("https://broken-fallback.example.net\n"),
                    requests.ConnectionError("fallback also down"),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
            with self.assertRaises(client.DelfanNetworkError):
                delfan.bootstrap()
            self.assertEqual(client.load_config(cfg_path).base_url, "https://original-saved.example.org")

    def test_bootstrap_logged_out_resets_langueg(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            fake_http = FakeSession(
                [
                    FakeResponse(self._bootstrap_payload()),
                    FakeResponse(self._bootstrap_payload(info_overrides={"login": "F", "msg": "expired"})),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
            delfan.bootstrap()
            self.assertEqual(delfan.langueg, "fa")
            session2 = delfan.bootstrap()
            self.assertFalse(session2.logged_in)
            self.assertEqual(delfan.langueg, "")

    def test_bootstrap_malformed_and_invalid_nested_json(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            # Malformed JSON on active + fallback fails -> DelfanNetworkError
            fake_bad = FakeSession(
                [
                    FakeResponse("{not-json"),
                    FakeResponse("https://fb.example.org"),
                    FakeResponse("[1, 2, 3]"),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_bad)
            with self.assertRaises(client.DelfanNetworkError):
                delfan.bootstrap()

            # Valid top-level dict with invalid nested infos JSON string -> DelfanAPIError
            fake_nested = FakeSession([FakeResponse({"infos": "{broken-array"})])
            delfan2 = client.DelfanClient(config_path=cfg_path, session=fake_nested)
            with self.assertRaises(client.DelfanAPIError):
                delfan2.bootstrap()


class TestLogin(unittest.TestCase):
    def test_login_success_saves_credentials_and_bootstraps(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            login_resp = {
                "infos": json.dumps(
                    [
                        {
                            "login": "T",
                            "user_name": "09123456789",
                            "token": "tok_new_login_1234567890",
                        }
                    ]
                )
            }
            bootstrap_resp = {
                "infos": json.dumps(
                    [
                        {
                            "auth": "AUTH_AFTER_LOGIN",
                            "login": "T",
                            "user_name": "09123456789",
                            "token": "tok_new_login_1234567890",
                            "name": "کاربر",
                            "stete_account": "T",
                            "tosal": "1406/01/01",
                            "langueg_title_movies": "fa",
                        }
                    ],
                    ensure_ascii=False,
                ),
                "q1": "7",
                "q2": "8",
                "night_mode": "u1",
                "tx_size": "s1",
            }
            fake_http = FakeSession([FakeResponse(login_resp), FakeResponse(bootstrap_resp)])
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)

            session_info = delfan.login(" 09123456789 ", "mysecretpass")

            self.assertTrue(session_info.logged_in)
            self.assertEqual(session_info.user_name, "09123456789")
            self.assertEqual(delfan.an, client.compute_an_hash("7", "8"))
            self.assertIn("AUTH_AFTER_LOGIN", delfan.body)

            self.assertEqual(len(fake_http.calls), 2)
            login_data = fake_http.calls[0]["data"]
            self.assertEqual(login_data["user_name"], "09123456789")
            self.assertEqual(login_data["pass"], "mysecretpass")
            self.assertEqual(login_data["app_verion"], "2")
            self.assertEqual(login_data["apname"], "Delfan")
            self.assertEqual(login_data["is_tv"], "No")

            saved = client.load_config(cfg_path)
            self.assertEqual(saved.user_name, "09123456789")
            self.assertEqual(saved.token, "tok_new_login_1234567890")

    def test_login_errors_and_validation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            fake_http = FakeSession(
                [
                    FakeResponse({"infos": json.dumps([{"login": "E", "msg": "کد تایید لازم است"}])}),
                    FakeResponse({"infos": json.dumps([{"login": "F", "msg": "رمز عبور اشتباه است"}])}),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)

            with self.assertRaisesRegex(client.DelfanAuthError, "11 digits"):
                delfan.login("09123", "pass")
            with self.assertRaisesRegex(client.DelfanAuthError, "11 digits"):
                delfan.login("۰۹۱۲۳۴۵۶۷۸۹", "pass")
            with self.assertRaisesRegex(client.DelfanAuthError, "Password"):
                delfan.login("09123456789", "")
            self.assertEqual(len(fake_http.calls), 0)

            with self.assertRaisesRegex(client.DelfanAuthError, "کد تایید لازم است"):
                delfan.login("09123456789", "pass1")
            with self.assertRaisesRegex(client.DelfanAuthError, "رمز عبور اشتباه است"):
                delfan.login("09123456789", "pass2")

    def test_login_uses_fallback_when_active_url_unreachable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            client.save_config(
                client.DelfanConfig(
                    android_id="1122334455667788",
                    base_url="http://unreachable.example.test",
                ),
                cfg_path,
            )
            fake_http = FakeSession(
                [
                    requests.ConnectionError("dead"),
                    FakeResponse("<html>not json</html>"),
                    FakeResponse("https://live-fallback.example.org\n"),
                    FakeResponse(
                        {
                            "infos": json.dumps(
                                [{"login": "T", "user_name": "09123456789", "token": "tok_fallback_123456789"}]
                            )
                        }
                    ),
                    FakeResponse(
                        {
                            "infos": json.dumps(
                                [
                                    {
                                        "auth": "AUTH_FB",
                                        "login": "T",
                                        "user_name": "09123456789",
                                        "token": "tok_fallback_123456789",
                                    }
                                ]
                            ),
                            "q1": "1",
                            "q2": "2",
                            "night_mode": "u",
                            "tx_size": "s",
                        }
                    ),
                ]
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
            session_info = delfan.login("09123456789", "secret")
            self.assertTrue(session_info.logged_in)
            self.assertEqual(delfan.base_url, "https://live-fallback.example.org")
            self.assertEqual(client.load_config(cfg_path).base_url, "https://live-fallback.example.org")

    def test_logout_clears_credentials_and_preserves_device_and_base_url(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            client.save_config(
                client.DelfanConfig(
                    android_id="aa11bb22cc33dd44",
                    user_name="09123456789",
                    token="secret_tok_123456",
                    base_url="https://mirror.example.org",
                ),
                cfg_path,
            )
            delfan = client.DelfanClient(config_path=cfg_path, session=FakeSession([]))
            delfan.body = "some_body"
            delfan.logout()

            self.assertEqual(delfan.body, "")
            reloaded = client.load_config(cfg_path)
            self.assertEqual(reloaded.android_id, "aa11bb22cc33dd44")
            self.assertEqual(reloaded.base_url, "https://mirror.example.org")
            self.assertEqual(reloaded.user_name, "")
            self.assertEqual(reloaded.token, "")


class TestSearchAndDetails(unittest.TestCase):
    def _make_bootstrapped_client(
        self,
        tmp: str,
        extra_responses: list[FakeResponse],
    ) -> tuple[client.DelfanClient, FakeSession]:
        cfg_path = Path(tmp) / "config.json"
        bootstrap_resp = FakeResponse(
            {
                "infos": json.dumps(
                    [
                        {
                            "auth": "BOOT_AUTH",
                            "login": "T",
                            "user_name": "09123456789",
                            "token": "tok_valid_1234567890",
                            "langueg_title_movies": "fa",
                        }
                    ]
                ),
                "q1": "10",
                "q2": "20",
                "night_mode": "night_u",
                "tx_size": "tx_0",
            }
        )
        fake_http = FakeSession([bootstrap_resp, *extra_responses])
        delfan = client.DelfanClient(config_path=cfg_path, session=fake_http)
        return delfan, fake_http

    def test_search_params_utf8_is_end_and_token_rotation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            search_resp = FakeResponse(
                {
                    "state_all": "T",
                    "is_end": "T",
                    "q1": "100",
                    "q2": "200",
                    "tx_size": "tx_rotated",
                    "all": json.dumps(
                        [
                            {
                                "videos_id": "555",
                                "title": "جدایی نادر از سیمین",
                                "year": "2011",
                                "imdb": "8.3",
                                "img": "http://img.test/555.jpg",
                            }
                        ],
                        ensure_ascii=False,
                    ),
                }
            )
            delfan, fake_http = self._make_bootstrapped_client(tmp, [search_resp])

            items, is_end = delfan.search(
                "جدایی",
                media_type="movie",
                dub="sub",
                exact=True,
                page=2,
            )

            self.assertTrue(is_end)
            self.assertEqual(len(items), 1)
            self.assertEqual(items[0].video_id, "555")
            self.assertEqual(items[0].title, "جدایی نادر از سیمین")
            self.assertEqual(items[0].year, "2011")
            self.assertEqual(items[0].imdb, "8.3")
            self.assertEqual(items[0].thumbnail_url, "http://img.test/555.jpg")

            # Verify search request URL & payload
            search_call = fake_http.calls[1]
            self.assertEqual(
                search_call["url"],
                f"{client.DEFAULT_BASE_URL}/app-plus/vp1.php?key={client.API_KEY}&action=filter_search&pageno=2",
            )
            data = search_call["data"]
            self.assertEqual(data["search_text"], "جدایی")
            self.assertEqual(data["type"], "movie")
            self.assertEqual(data["dub"], "sub")
            self.assertEqual(data["StateCheckSearchDagig"], "T")
            self.assertEqual(data["an"], client.compute_an_hash("10", "20"))
            self.assertEqual(data["u_s"], "night_u")
            self.assertEqual(data["s_n"], "tx_0")
            self.assertEqual(data["langueg"], "fa")
            self.assertEqual(data["apname"], "Delfan")
            self.assertEqual(data["body"], delfan.body)

            # Verify rotating tokens updated after search
            self.assertEqual(delfan.q1, "100")
            self.assertEqual(delfan.q2, "200")
            self.assertEqual(delfan.s_n, "tx_rotated")
            self.assertEqual(delfan.an, client.compute_an_hash("100", "200"))

    def test_search_error_raises_api_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            err_resp = FakeResponse({"state_all": "F", "msg": "دسترسی غیرمجاز"})
            delfan, _ = self._make_bootstrapped_client(tmp, [err_resp])
            with self.assertRaisesRegex(client.DelfanAPIError, "دسترسی غیرمجاز"):
                delfan.search("test")

    def test_get_details_movie_parses_links_subtitles_cdn_and_rotates_tokens(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            det_resp = FakeResponse(
                {
                    "state_all": "T",
                    "q1": "3",
                    "q2": "4",
                    "tx_size": "tx_det",
                    "detiles": json.dumps(
                        [
                            {
                                "id": "555",
                                "title": "Inception",
                                "year": "2010",
                                "imdb_rating": "8.8",
                                "is_movie": "1",
                                "htt": "https://",
                                "video_sizer": "s1.",
                                "search_play": "cdn",
                                "ply": ".example",
                                "have_hd": "/",
                                "subtitles": json.dumps(
                                    [{"title": "Persian SRT", "link": "https://sub.test/fa.srt"}]
                                ),
                                "download_link": json.dumps(
                                    [
                                        {
                                            "id": "10",
                                            "name": "1080p BluRay",
                                            "link": "http://old.test/m/inc1080.mp4",
                                            "subtitle": "https://sub.test/embed.srt",
                                            "video_size": "2.1 GB",
                                            "end": "?e=1",
                                            "BtnPlayOnline": "TFT",
                                            "BtnPlayVlc": "TTT",
                                            "BtnPlayMx": "TFF",
                                        }
                                    ]
                                ),
                            }
                        ]
                    ),
                }
            )
            delfan, fake_http = self._make_bootstrapped_client(tmp, [det_resp])
            details = delfan.get_details("555")

            det_call = fake_http.calls[1]
            self.assertEqual(
                det_call["url"],
                f"{client.DEFAULT_BASE_URL}/app-plus/vp1.php?key={client.API_KEY}&action=detials",
            )
            self.assertEqual(det_call["data"]["id"], "555")
            self.assertEqual(det_call["data"]["is_mobile"], "1")
            self.assertEqual(det_call["data"]["apname"], "Delfan")

            self.assertTrue(details.is_movie)
            self.assertEqual(details.title, "Inception")
            self.assertEqual(details.imdb, "8.8")
            self.assertEqual(details.cdn.htt, "https://")
            self.assertEqual(delfan.cdn, details.cdn)
            self.assertEqual(len(details.subtitles), 1)
            self.assertEqual(details.subtitles[0].link, "https://sub.test/fa.srt")
            self.assertEqual(len(details.movie_links), 1)
            self.assertEqual(details.movie_links[0].btn_play_online, "TFT")
            self.assertEqual(details.movie_links[0].btn_play_vlc, "TTT")
            self.assertEqual(details.movie_links[0].btn_play_mx, "TFF")
            self.assertEqual(details.seasons, [])
            self.assertEqual(delfan.an, client.compute_an_hash("3", "4"))
            self.assertEqual(delfan.s_n, "tx_det")

    def test_get_details_series_parses_seasons(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            det_resp = FakeResponse(
                {
                    "state_all": "T",
                    "q1": "5",
                    "q2": "6",
                    "tx_size": "tx_s",
                    "detiles": [
                        {
                            "id": "777",
                            "title": "Breaking Bad",
                            "is_movie": "0",
                            "htt": "https://",
                            "video_sizer": "s2.",
                            "search_play": "cdn",
                            "ply": ".example",
                            "have_hd": "/",
                            "subtitles": "[]",
                            "download_link": json.dumps(
                                [
                                    {
                                        "session_title": "Season 1",
                                        "links": json.dumps(
                                            [
                                                {
                                                    "id": "101",
                                                    "name": "E01 720p",
                                                    "link": "http://old.test/s/s01e01.mkv",
                                                    "subtitle": "",
                                                    "video_size": "450 MB",
                                                    "end": "?k=ep1",
                                                    "BtnPlayOnline": "TTT",
                                                    "BtnPlayVlc": "TFT",
                                                    "BtnPlayMx": "TFF",
                                                }
                                            ]
                                        ),
                                    },
                                    {
                                        "session_title": "Season 2",
                                        "links": [
                                            {
                                                "id": "201",
                                                "name": "E01 1080p",
                                                "link": "http://old.test/s/s02e01.mkv",
                                                "subtitle": "",
                                                "video_size": "900 MB",
                                                "end": "?k=ep2",
                                                "BtnPlayOnline": "TFF",
                                                "BtnPlayVlc": "TFF",
                                                "BtnPlayMx": "TFF",
                                            }
                                        ],
                                    },
                                ]
                            ),
                        }
                    ],
                }
            )
            delfan, _ = self._make_bootstrapped_client(tmp, [det_resp])
            details = delfan.get_details("777")

            self.assertFalse(details.is_movie)
            self.assertEqual(details.movie_links, [])
            self.assertEqual(len(details.seasons), 2)
            self.assertEqual(details.seasons[0].session_title, "Season 1")
            self.assertEqual(details.seasons[0].links[0].name, "E01 720p")
            self.assertEqual(details.seasons[1].session_title, "Season 2")
            self.assertEqual(details.seasons[1].links[0].name, "E01 1080p")

    def test_get_details_error_raises_api_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            err_resp = FakeResponse({"state_all": "F", "msg": "ویدیو یافت نشد"})
            delfan, _ = self._make_bootstrapped_client(tmp, [err_resp])
            with self.assertRaisesRegex(client.DelfanAPIError, "ویدیو یافت نشد"):
                delfan.get_details("999")

    def test_body_not_rewrapped_and_tokens_rotate_across_search_then_details(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            search_resp = FakeResponse(
                {
                    "state_all": "T",
                    "is_end": "T",
                    "q1": "11",
                    "q2": "22",
                    "tx_size": "tx_after_search",
                    "all": "[]",
                }
            )
            det_resp = FakeResponse(
                {
                    "state_all": "T",
                    "q1": "33",
                    "q2": "44",
                    "tx_size": "tx_after_details",
                    "detiles": [
                        {
                            "id": "1",
                            "title": "Test",
                            "is_movie": "1",
                            "htt": "",
                            "subtitles": "[]",
                            "download_link": "[]",
                        }
                    ],
                }
            )
            delfan, fake_http = self._make_bootstrapped_client(tmp, [search_resp, det_resp])

            delfan.search("x")
            body_after_bootstrap = delfan.body
            delfan.get_details("1")

            self.assertEqual(len(fake_http.calls), 3)
            self.assertEqual(fake_http.calls[1]["data"]["body"], body_after_bootstrap)
            self.assertEqual(fake_http.calls[2]["data"]["body"], body_after_bootstrap)
            self.assertEqual(fake_http.calls[2]["data"]["an"], client.compute_an_hash("11", "22"))
            self.assertEqual(fake_http.calls[2]["data"]["s_n"], "tx_after_search")
            self.assertEqual(delfan.an, client.compute_an_hash("33", "44"))
            self.assertEqual(delfan.s_n, "tx_after_details")

    def test_search_empty_items_sets_is_end_true(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            search_resp = FakeResponse({"state_all": "T", "is_end": "F", "all": "[]"})
            delfan, _ = self._make_bootstrapped_client(tmp, [search_resp])
            items, is_end = delfan.search("nothing")
            self.assertEqual(items, [])
            self.assertTrue(is_end)

    def test_get_details_empty_video_id_raises_value_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            delfan, fake_http = self._make_bootstrapped_client(tmp, [])
            with self.assertRaises(ValueError):
                delfan.get_details("")
            with self.assertRaises(ValueError):
                delfan.get_details("   ")
            self.assertEqual(len(fake_http.calls), 0)

    def test_search_and_details_malformed_http_and_timeout_errors(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            # Search: malformed JSON, non-dict JSON, invalid nested array, HTTP 500, Timeout
            delfan, _ = self._make_bootstrapped_client(
                tmp,
                [
                    FakeResponse("{bad json"),
                    FakeResponse("[1, 2]"),
                    FakeResponse({"state_all": "T", "all": "{invalid-array"}),
                    FakeResponse("server error", status_code=500),
                    requests.Timeout("search timed out"),
                ],
            )
            with self.assertRaises(client.DelfanAPIError):
                delfan.search("q")
            with self.assertRaises(client.DelfanAPIError):
                delfan.search("q")
            with self.assertRaises(client.DelfanAPIError):
                delfan.search("q")
            with self.assertRaises(client.DelfanNetworkError):
                delfan.search("q")
            with self.assertRaises(client.DelfanNetworkError):
                delfan.search("q")

            # Details: malformed JSON, non-dict JSON, invalid nested array, HTTP 503, Timeout
            delfan2, _ = self._make_bootstrapped_client(
                tmp,
                [
                    FakeResponse("not-json"),
                    FakeResponse("[]"),
                    FakeResponse({"state_all": "T", "detiles": "{bad-nested"}),
                    FakeResponse("unavailable", status_code=503),
                    requests.Timeout("details timed out"),
                ],
            )
            with self.assertRaises(client.DelfanAPIError):
                delfan2.get_details("12")
            with self.assertRaises(client.DelfanAPIError):
                delfan2.get_details("12")
            with self.assertRaises(client.DelfanAPIError):
                delfan2.get_details("12")
            with self.assertRaises(client.DelfanNetworkError):
                delfan2.get_details("12")
            with self.assertRaises(client.DelfanNetworkError):
                delfan2.get_details("12")


class TestPlayer(unittest.TestCase):
    def test_build_mpv_command(self) -> None:
        self.assertEqual(
            player.build_mpv_command("https://cdn.test/v.mp4"),
            ["mpv", "--", "https://cdn.test/v.mp4"],
        )
        self.assertEqual(
            player.build_mpv_command(
                "https://cdn.test/v.mp4",
                subtitle_url="https://cdn.test/sub.srt",
                title="My Movie",
                mpv_bin="/usr/bin/mpv",
                extra_args=["--fs"],
            ),
            [
                "/usr/bin/mpv",
                "--force-media-title=My Movie",
                "--sub-file=https://cdn.test/sub.srt",
                "--fs",
                "--",
                "https://cdn.test/v.mp4",
            ],
        )
        with self.assertRaises(ValueError):
            player.build_mpv_command("   ")

    def test_launch_mpv_missing_binary_raises(self) -> None:
        with mock.patch("player.shutil.which", return_value=None):
            with self.assertRaises(FileNotFoundError):
                player.launch_mpv("https://cdn.test/v.mp4")

    def test_launch_mpv_explicit_missing_path_raises(self) -> None:
        with self.assertRaises(FileNotFoundError):
            player.launch_mpv("https://cdn.test/v.mp4", mpv_bin="/nonexistent/path/to/mpv")

    def test_launch_mpv_runs_subprocess_without_shell(self) -> None:
        fake_proc = mock.Mock(returncode=0)
        with (
            mock.patch("player.shutil.which", return_value="/usr/bin/mpv"),
            mock.patch("player.subprocess.run", return_value=fake_proc) as run_mock,
        ):
            rc = player.launch_mpv(
                "https://cdn.test/v.mp4",
                subtitle_url="https://cdn.test/fa.srt",
                title="Film",
            )
        self.assertEqual(rc, 0)
        run_mock.assert_called_once_with(
            [
                "/usr/bin/mpv",
                "--force-media-title=Film",
                "--sub-file=https://cdn.test/fa.srt",
                "--",
                "https://cdn.test/v.mp4",
            ],
            check=False,
        )


class FakeCLIClient:
    def __init__(self, *, logged_in: bool = True, stete_account: str = "T") -> None:
        self.config = client.DelfanConfig(
            android_id="deadbeef01234567",
            user_name="09123456789" if logged_in else "",
            token="SECRET_TOKEN_NEVER_PRINT" if logged_in else "",
            base_url="https://active.example.org",
        )
        self.base_url = self.config.base_url
        self.logged_out = False
        self.login_args: tuple[str, str] | None = None
        self.search_calls: list[dict] = []
        self._logged_in = logged_in
        self._stete_account = stete_account
        self.session: client.UserSession | None = self.bootstrap()

    def bootstrap(self) -> client.UserSession:
        session = client.UserSession(
            logged_in=self._logged_in,
            user_name=self.config.user_name,
            name="Ali" if self._logged_in else "",
            stete_account=self._stete_account if self._logged_in else "",
            tosal="1406/05/01" if self._logged_in else "",
            base_url=self.base_url,
            android_id=self.config.android_id,
        )
        self.session = session
        return session

    def login(self, phone: str, password: str) -> client.UserSession:
        self.login_args = (phone, password)
        self.config.user_name = phone
        self._logged_in = True
        return self.bootstrap()

    def logout(self) -> None:
        self.logged_out = True
        self._logged_in = False
        self.config.user_name = ""
        self.config.token = ""
        self.session = None

    def search(self, query: str = "", **kwargs: object) -> tuple[list[client.SearchItem], bool]:
        self.search_calls.append({"query": query, **kwargs})
        page = kwargs.get("page", 1)
        if page == 1:
            return (
                [client.SearchItem("10", "Movie One", "2024", "7.5", "")],
                False,
            )
        return (
            [client.SearchItem("20", "Movie Two", "2025", "8.1", "")],
            True,
        )

    def get_details(self, video_id: str) -> client.VideoDetails:
        cdn = client.CdnRewriteParts(
            htt="https://",
            video_sizer="cdn.",
            search_play="delfan",
            ply=".test",
            have_hd="/",
        )
        if video_id == "20":
            return client.VideoDetails(
                video_id="20",
                title="Movie Two",
                is_movie=True,
                cdn=cdn,
                subtitles=[
                    client.SubtitleItem("Persian 1", "https://sub.test/1.srt"),
                    client.SubtitleItem("Link Dup", "https://sub.test/link.srt"),
                ],
                movie_links=[
                    client.MediaLink(
                        id="1",
                        name="1080p",
                        link="http://origin.test/m/two.mp4",
                        subtitle="https://sub.test/link.srt",
                        video_size="1.5 GB",
                        end="?t=9",
                        btn_play_online="TFT",
                        btn_play_vlc="TFF",
                    )
                ],
                seasons=[],
            )
        return client.VideoDetails(
            video_id="99",
            title="Show",
            is_movie=False,
            cdn=cdn,
            subtitles=[],
            movie_links=[],
            seasons=[
                client.Season(
                    session_title="Season 1",
                    links=[
                        client.MediaLink(
                            id="1",
                            name="Episode 1",
                            link="http://origin.test/s/ep1.mkv",
                            end="?e=1",
                            btn_play_online="TFF",
                            btn_play_vlc="TTT",
                        )
                    ],
                )
            ],
        )


class TestCLI(unittest.TestCase):
    def test_status_prints_info_without_leaking_token(self) -> None:
        fake = FakeCLIClient()
        out: list[str] = []
        rc = cli.main(
            ["status"],
            client_factory=lambda _path: fake,
            output_fn=out.append,
        )
        self.assertEqual(rc, 0)
        joined = "\n".join(out)
        self.assertIn("https://active.example.org", joined)
        self.assertIn("deadbeef01234567", joined)
        self.assertIn("09123456789", joined)
        self.assertIn("Account:    T", joined)
        self.assertNotIn("SECRET_TOKEN_NEVER_PRINT", joined)

    def test_login_and_logout(self) -> None:
        fake = FakeCLIClient()
        out: list[str] = []
        rc = cli.main(
            ["login", "--phone", "09123456789"],
            client_factory=lambda _path: fake,
            getpass_fn=lambda _prompt: "topsecret",
            output_fn=out.append,
        )
        self.assertEqual(rc, 0)
        self.assertEqual(fake.login_args, ("09123456789", "topsecret"))
        self.assertNotIn("topsecret", "\n".join(out))
        self.assertNotIn("SECRET_TOKEN_NEVER_PRINT", "\n".join(out))

        out.clear()
        rc = cli.main(
            ["logout"],
            client_factory=lambda _path: fake,
            output_fn=out.append,
        )
        self.assertEqual(rc, 0)
        self.assertTrue(fake.logged_out)

    def test_search_pagination_pick_movie_dedup_subtitle_and_launch_mpv(self) -> None:
        fake = FakeCLIClient()
        out: list[str] = []
        # Inputs: 'n' for page 2, '1' for Movie Two, '1' for 1080p, '2' for Link Dup subtitle
        answers = iter(["n", "1", "1", "2"])
        launched: list[dict] = []

        def fake_launch(stream_url: str, *, subtitle_url: str | None = None, title: str | None = None) -> int:
            launched.append({"url": stream_url, "sub": subtitle_url, "title": title})
            return 0

        rc = cli.main(
            ["search", "Movie", "--type", "movie", "--dub", "sub", "--exact"],
            client_factory=lambda _path: fake,
            input_fn=lambda _prompt: next(answers),
            output_fn=out.append,
            launch_mpv_fn=fake_launch,
        )
        self.assertEqual(rc, 0)
        self.assertEqual(len(fake.search_calls), 2)
        self.assertEqual(fake.search_calls[0]["page"], 1)
        self.assertEqual(fake.search_calls[1]["page"], 2)
        self.assertTrue(fake.search_calls[0]["exact"])
        # Subtitle link "https://sub.test/link.srt" must appear only once (deduplicated)
        sub_prompt_lines = [line for line in out if "Link Dup" in line or "Link subtitle" in line]
        self.assertEqual(len(sub_prompt_lines), 1)
        self.assertEqual(
            launched,
            [
                {
                    "url": "https://cdn.delfan.test/m/two.mp4?t=9&s=mpp",
                    "sub": "https://sub.test/link.srt",
                    "title": "Movie Two - 1080p",
                }
            ],
        )

    def test_play_series_vcp_print_only(self) -> None:
        fake = FakeCLIClient()
        out: list[str] = []
        answers = iter(["1", "1"])  # Season 1 -> Episode 1
        launched: list[dict] = []

        rc = cli.main(
            ["play", "99", "--mode", "vcp", "--print-only"],
            client_factory=lambda _path: fake,
            input_fn=lambda _prompt: next(answers),
            output_fn=out.append,
            launch_mpv_fn=lambda *a, **kw: launched.append({}) or 0,
        )
        self.assertEqual(rc, 0)
        self.assertEqual(launched, [])
        self.assertIn("https://cdn.delfan.test/s/ep1.mkv?e=1&s=vcp", "\n".join(out))

    def test_config_flag_and_error_handling(self) -> None:
        seen_paths: list[Path] = []
        fake = FakeCLIClient()
        out: list[str] = []
        errs: list[str] = []

        def factory(path: Path) -> FakeCLIClient:
            seen_paths.append(path)
            return fake

        rc = cli.main(
            ["--config", "/tmp/custom-delfan.json", "status"],
            client_factory=factory,
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc, 0)
        self.assertEqual(seen_paths, [Path("/tmp/custom-delfan.json")])

        # Ctrl+C handling
        rc_int = cli.main(
            ["login"],
            client_factory=factory,
            input_fn=lambda _p: (_ for _ in ()).throw(KeyboardInterrupt()),
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_int, 130)

        # EOFError handling
        rc_eof = cli.main(
            ["login"],
            client_factory=factory,
            input_fn=lambda _p: (_ for _ in ()).throw(EOFError()),
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_eof, 0)

        # DelfanError handling
        def fail_factory(_path: Path) -> FakeCLIClient:
            raise client.DelfanNetworkError("network down")

        errs.clear()
        rc_err = cli.main(
            ["status"],
            client_factory=fail_factory,
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_err, 1)
        self.assertIn("network down", "\n".join(errs))

    def test_cli_unique_link_subtitle_is_offered(self) -> None:
        class UniqueSubClient(FakeCLIClient):
            def get_details(self, video_id: str) -> client.VideoDetails:
                details = super().get_details("20")
                details.movie_links[0].subtitle = "https://sub.test/unique-link.srt"
                return details

        fake = UniqueSubClient()
        out: list[str] = []
        # Select quality 1, then subtitle 3 (the unique link-level subtitle)
        answers = iter(["1", "3"])
        launched: list[dict] = []

        rc = cli.main(
            ["play", "20"],
            client_factory=lambda _p: fake,
            input_fn=lambda _p: next(answers),
            output_fn=out.append,
            launch_mpv_fn=lambda url, **kw: launched.append({"url": url, **kw}) or 0,
        )
        self.assertEqual(rc, 0)
        self.assertEqual(launched[0]["subtitle_url"], "https://sub.test/unique-link.srt")

    def test_cli_annotations_and_vip_subscription_gating(self) -> None:
        class GatedClient(FakeCLIClient):
            def get_details(self, video_id: str) -> client.VideoDetails:
                return client.VideoDetails(
                    video_id=video_id,
                    title="Gated Film",
                    is_movie=True,
                    cdn=client.CdnRewriteParts(htt="https://", video_sizer="cdn.", ply="test/"),
                    movie_links=[
                        client.MediaLink(
                            id="1",
                            name="VIP 1080p",
                            link="http://origin.test/m/vip.mp4",
                            end="?e=1",
                            btn_play_online="TTT",
                            btn_play_vlc="TTF",
                        ),
                        client.MediaLink(
                            id="2",
                            name="Disabled 720p",
                            link="http://origin.test/m/off.mp4",
                            end="?e=2",
                            btn_play_online="FFF",
                            btn_play_vlc="FTT",
                        ),
                    ],
                )

        # 1. Logged out user selecting VIP (TTT) -> DelfanAuthError asking to log in
        out: list[str] = []
        errs: list[str] = []
        rc_logged_out = cli.main(
            ["play", "50", "--print-only"],
            client_factory=lambda _p: GatedClient(logged_in=False),
            input_fn=lambda _p: "1",
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_logged_out, 1)
        self.assertIn("[VIP]", "\n".join(out))
        self.assertIn("[disabled]", "\n".join(out))
        self.assertIn("log in", "\n".join(errs).lower())

        # 2. Logged in user without active subscription (stete_account="F") selecting VIP (TTF in vcp)
        out.clear()
        errs.clear()
        rc_no_sub = cli.main(
            ["play", "50", "--mode", "vcp", "--print-only"],
            client_factory=lambda _p: GatedClient(logged_in=True, stete_account="F"),
            input_fn=lambda _p: "1",
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_no_sub, 1)
        self.assertIn("[VIP]", "\n".join(out))
        self.assertIn("[disabled]", "\n".join(out))
        self.assertIn("subscription", "\n".join(errs).lower())

        # 3. Logged in user WITH active subscription (stete_account="T") selecting VIP (TTT) -> succeeds
        out.clear()
        errs.clear()
        rc_vip_ok = cli.main(
            ["play", "50", "--mode", "mpp", "--print-only"],
            client_factory=lambda _p: GatedClient(logged_in=True, stete_account="T"),
            input_fn=lambda _p: "1",
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_vip_ok, 0)
        self.assertIn("https://cdn.test/m/vip.mp4?e=1&s=mpp", "\n".join(out))

        # 4. Selecting disabled link (FFF) -> fails cleanly with exit code 1
        out.clear()
        errs.clear()
        rc_disabled = cli.main(
            ["play", "50", "--mode", "mpp", "--print-only"],
            client_factory=lambda _p: GatedClient(logged_in=True, stete_account="T"),
            input_fn=lambda _p: "2",
            output_fn=out.append,
            error_fn=errs.append,
        )
        self.assertEqual(rc_disabled, 1)
        self.assertIn("disabled", "\n".join(errs).lower())

    def test_cli_empty_search_movie_links_seasons_and_mpv_oserror(self) -> None:
        class EmptyClient(FakeCLIClient):
            def search(self, query: str = "", **kwargs: object) -> tuple[list[client.SearchItem], bool]:
                return [], True

            def get_details(self, video_id: str) -> client.VideoDetails:
                if video_id == "empty-movie":
                    return client.VideoDetails(
                        video_id="empty-movie",
                        title="Empty Movie",
                        is_movie=True,
                        cdn=client.CdnRewriteParts(),
                        movie_links=[],
                    )
                return client.VideoDetails(
                    video_id="empty-series",
                    title="Empty Series",
                    is_movie=False,
                    cdn=client.CdnRewriteParts(),
                    seasons=[],
                )

        out: list[str] = []
        rc_search = cli.main(
            ["search", "none"],
            client_factory=lambda _p: EmptyClient(),
            output_fn=out.append,
        )
        self.assertEqual(rc_search, 0)
        self.assertIn("No results found.", "\n".join(out))

        out.clear()
        rc_movie = cli.main(
            ["play", "empty-movie"],
            client_factory=lambda _p: EmptyClient(),
            output_fn=out.append,
        )
        self.assertEqual(rc_movie, 0)
        self.assertIn("No playable links", "\n".join(out))

        out.clear()
        rc_series = cli.main(
            ["play", "empty-series"],
            client_factory=lambda _p: EmptyClient(),
            output_fn=out.append,
        )
        self.assertEqual(rc_series, 0)
        self.assertIn("No seasons", "\n".join(out))

        # OSError / PermissionError from launch_mpv exits cleanly with code 1
        errs: list[str] = []
        answers = iter(["1", "0"])
        rc_perm = cli.main(
            ["play", "20"],
            client_factory=lambda _p: FakeCLIClient(),
            input_fn=lambda _p: next(answers),
            output_fn=out.append,
            error_fn=errs.append,
            launch_mpv_fn=lambda *a, **kw: (_ for _ in ()).throw(PermissionError("permission denied")),
        )
        self.assertEqual(rc_perm, 1)
        self.assertIn("permission denied", "\n".join(errs).lower())


if __name__ == "__main__":
    unittest.main()
