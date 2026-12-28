"""Unit tests for the S3 + GitHub-authenticated private assets Lambda."""

import base64
import json
import os
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lambda"))
import assets_auth


def _basic(user: str, password: str) -> str:
    encoded = base64.b64encode(f"{user}:{password}".encode("utf-8")).decode("ascii")
    return f"Basic {encoded}"


def _event(
    path: str = "/fonts/sf-pro-font.tar.gz",
    method: str = "GET",
    auth: str | None = None,
):
    headers = {}
    if auth is not None:
        headers["authorization"] = auth
    return {
        "rawPath": path,
        "headers": headers,
        "requestContext": {"http": {"method": method, "path": path}},
    }


class _FakeHTTPResponse:
    def __init__(self, status: int, payload: dict, scopes: str = "repo, read:org"):
        self.status = status
        self._body = json.dumps(payload).encode("utf-8")
        self.headers = {"X-OAuth-Scopes": scopes}

    def read(self):
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


class AssetsAuthTests(unittest.TestCase):
    def setUp(self):
        assets_auth._TOKEN_CACHE.clear()
        assets_auth._S3_CLIENT = None
        self.env = mock.patch.dict(
            os.environ,
            {
                "ASSETS_BUCKET": "nixed-test-assets",
                "ALLOWED_GITHUB_USER_ID": "90160941",
                "ALLOWED_GITHUB_LOGIN": "and-rs",
                "REQUIRED_GITHUB_SCOPE": "repo",
                "PRESIGN_TTL_SECONDS": "60",
            },
        )
        self.env.start()

    def tearDown(self):
        self.env.stop()

    def test_rejects_non_get_head_methods(self):
        resp = assets_auth.handler(_event(method="POST"), None)
        self.assertEqual(resp["statusCode"], 405)
        self.assertEqual(resp["headers"]["Allow"], "GET, HEAD")

    def test_rejects_invalid_and_traversal_paths_before_github(self):
        bad_paths = [
            "/",
            "/robots.txt",
            "/fonts/../secret.tar.gz",
            "/fonts/sub/dir.tar.gz",
            "/fonts/InvalidCaps.tar.gz",
            "/fonts/not-tar.zip",
            "/cache/foo.narinfo",
        ]
        with mock.patch("urllib.request.urlopen") as mock_open:
            for path in bad_paths:
                resp = assets_auth.handler(_event(path=path), None)
                self.assertEqual(resp["statusCode"], 404, msg=path)
            mock_open.assert_not_called()

    def test_rejects_missing_or_malformed_auth_before_github(self):
        bad_auths = [
            None,
            "Bearer short",
            "Bearer not_a_github_token_1234567890",
            _basic("wrong-user", "gho_1234567890abcdef123456"),
            "Basic not-base64!!!",
            "Digest foo=bar",
        ]
        with mock.patch("urllib.request.urlopen") as mock_open:
            for auth in bad_auths:
                resp = assets_auth.handler(_event(auth=auth), None)
                self.assertEqual(resp["statusCode"], 401, msg=str(auth))
                self.assertIn("WWW-Authenticate", resp["headers"])
            mock_open.assert_not_called()

    def test_rejects_wrong_user_id_or_missing_scope(self):
        token = "gho_1234567890abcdef123456"
        with mock.patch(
            "urllib.request.urlopen",
            return_value=_FakeHTTPResponse(
                200, {"id": 999, "login": "and-rs"}, scopes="repo"
            ),
        ):
            resp = assets_auth.handler(_event(auth=_basic("and-rs", token)), None)
            self.assertEqual(resp["statusCode"], 403)

        assets_auth._TOKEN_CACHE.clear()
        with mock.patch(
            "urllib.request.urlopen",
            return_value=_FakeHTTPResponse(
                200, {"id": 90160941, "login": "and-rs"}, scopes="read:user"
            ),
        ):
            resp = assets_auth.handler(_event(auth=_basic("and-rs", token)), None)
            self.assertEqual(resp["statusCode"], 403)

    def test_valid_basic_and_head_redirect_and_cache_token(self):
        token = "gho_validtoken1234567890abcd"
        fake_s3 = mock.Mock()
        fake_s3.generate_presigned_url.return_value = "https://s3.example/presigned"

        with (
            mock.patch.object(assets_auth, "_get_s3_client", return_value=fake_s3),
            mock.patch(
                "urllib.request.urlopen",
                return_value=_FakeHTTPResponse(
                    200, {"id": 90160941, "login": "and-rs"}, scopes="repo, gist"
                ),
            ) as mock_open,
        ):
            resp_get = assets_auth.handler(
                _event(method="GET", auth=_basic("and-rs", token)), None
            )
            resp_head = assets_auth.handler(
                _event(method="HEAD", auth=f"Bearer {token}"), None
            )

            self.assertEqual(resp_get["statusCode"], 302)
            self.assertEqual(
                resp_get["headers"]["Location"], "https://s3.example/presigned"
            )
            self.assertEqual(resp_get["headers"]["Cache-Control"], "no-store")
            self.assertEqual(resp_head["statusCode"], 302)

            # Second request with the same token hits the in-memory cache.
            self.assertEqual(mock_open.call_count, 1)
            self.assertEqual(
                fake_s3.generate_presigned_url.call_args_list[0].args[0], "get_object"
            )
            self.assertEqual(
                fake_s3.generate_presigned_url.call_args_list[1].args[0], "head_object"
            )
            self.assertEqual(
                fake_s3.generate_presigned_url.call_args_list[0].kwargs["Params"],
                {"Bucket": "nixed-test-assets", "Key": "fonts/sf-pro-font.tar.gz"},
            )


if __name__ == "__main__":
    unittest.main()
