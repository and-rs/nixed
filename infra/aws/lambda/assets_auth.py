"""GitHub-authenticated presigned S3 redirect broker for private Nix font assets."""

import base64
import hashlib
import hmac
import json
import os
import re
import time
import urllib.error
import urllib.request

try:
    import boto3
    from botocore.config import Config
except ImportError:  # Allows running unit tests without boto3 installed locally.
    boto3 = None
    Config = None

FONT_PATH_RE = re.compile(r"^/fonts/([a-z0-9][a-z0-9._-]{0,127}\.tar\.gz)$")
GITHUB_TOKEN_RE = re.compile(r"^(?:gho|ghp)_[A-Za-z0-9_]{16,240}$")
GITHUB_USER_URL = "https://api.github.com/user"

POSITIVE_CACHE_TTL = 300
NEGATIVE_CACHE_TTL = 30
MAX_CACHE_ENTRIES = 64

_TOKEN_CACHE: dict[str, tuple[bool, float]] = {}
_S3_CLIENT = None

BASE_HEADERS = {
    "Cache-Control": "no-store",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
}


def _response(status: int, body: str = "", extra_headers: dict[str, str] | None = None):
    headers = dict(BASE_HEADERS)
    if extra_headers:
        headers.update(extra_headers)
    if body:
        headers.setdefault("Content-Type", "text/plain; charset=utf-8")
    return {"statusCode": status, "headers": headers, "body": body}


def _get_s3_client():
    global _S3_CLIENT
    if _S3_CLIENT is None:
        region = os.environ.get("AWS_REGION", "us-west-2")
        _S3_CLIENT = boto3.client(
            "s3",
            region_name=region,
            endpoint_url=f"https://s3.{region}.amazonaws.com",
            config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}),
        )
    return _S3_CLIENT


def _extract_token(headers: dict[str, str], allowed_login: str) -> str | None:
    auth = None
    for key, value in headers.items():
        if key.lower() == "authorization":
            auth = value
            break
    if not auth or not isinstance(auth, str):
        return None

    parts = auth.strip().split(" ", 1)
    if len(parts) != 2:
        return None
    scheme, credential = parts[0].lower(), parts[1].strip()

    if scheme == "bearer":
        token = credential
    elif scheme == "basic":
        try:
            decoded = base64.b64decode(credential, validate=True).decode("utf-8")
        except (ValueError, UnicodeDecodeError):
            return None
        if ":" not in decoded:
            return None
        username, token = decoded.split(":", 1)
        if not hmac.compare_digest(username, allowed_login):
            return None
    else:
        return None

    if not GITHUB_TOKEN_RE.fullmatch(token):
        return None
    return token


def _verify_github_token(
    token: str,
    allowed_user_id: int,
    allowed_login: str,
    required_scope: str,
    now: float | None = None,
) -> tuple[bool, bool]:
    """Return (authorized, upstream_error)."""
    current = time.monotonic() if now is None else now
    digest = hashlib.sha256(token.encode("utf-8")).hexdigest()

    cached = _TOKEN_CACHE.get(digest)
    if cached is not None:
        valid, expires_at = cached
        if current < expires_at:
            return valid, False
        _TOKEN_CACHE.pop(digest, None)

    req = urllib.request.Request(
        GITHUB_USER_URL,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "nixed-assets-broker",
        },
        method="GET",
    )

    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            if resp.status != 200:
                _cache_put(digest, False, current + NEGATIVE_CACHE_TTL)
                return False, False
            scopes_header = resp.headers.get("X-OAuth-Scopes", "")
            scopes = {s.strip() for s in scopes_header.split(",") if s.strip()}
            data = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        if err.code in (401, 403):
            _cache_put(digest, False, current + NEGATIVE_CACHE_TTL)
            return False, False
        return False, True
    except (urllib.error.URLError, TimeoutError, ValueError):
        return False, True

    user_id = data.get("id")
    login = data.get("login")
    valid = (
        isinstance(user_id, int)
        and user_id == allowed_user_id
        and isinstance(login, str)
        and hmac.compare_digest(login, allowed_login)
        and (not required_scope or required_scope in scopes)
    )
    ttl = POSITIVE_CACHE_TTL if valid else NEGATIVE_CACHE_TTL
    _cache_put(digest, valid, current + ttl)
    return valid, False


def _cache_put(key: str, value: bool, expires_at: float) -> None:
    if len(_TOKEN_CACHE) >= MAX_CACHE_ENTRIES:
        now = time.monotonic()
        expired = [k for k, (_, exp) in _TOKEN_CACHE.items() if exp <= now]
        for k in expired:
            _TOKEN_CACHE.pop(k, None)
        if len(_TOKEN_CACHE) >= MAX_CACHE_ENTRIES:
            _TOKEN_CACHE.clear()
    _TOKEN_CACHE[key] = (value, expires_at)


def handler(event, _context):
    http = event.get("requestContext", {}).get("http", {})
    method = str(http.get("method", "")).upper()
    if method not in ("GET", "HEAD"):
        return _response(405, "Method Not Allowed", {"Allow": "GET, HEAD"})

    raw_path = str(event.get("rawPath") or http.get("path") or "")
    if ".." in raw_path:
        return _response(404, "Not Found")
    match = FONT_PATH_RE.fullmatch(raw_path)
    if match is None:
        return _response(404, "Not Found")
    filename = match.group(1)

    bucket = os.environ["ASSETS_BUCKET"]
    allowed_user_id = int(os.environ["ALLOWED_GITHUB_USER_ID"])
    allowed_login = os.environ["ALLOWED_GITHUB_LOGIN"]
    required_scope = os.environ.get("REQUIRED_GITHUB_SCOPE", "repo")
    presign_ttl = int(os.environ.get("PRESIGN_TTL_SECONDS", "60"))

    headers = event.get("headers") or {}
    token = _extract_token(headers, allowed_login)
    if token is None:
        return _response(
            401,
            "Unauthorized",
            {"WWW-Authenticate": 'Basic realm="nixed-assets"'},
        )

    authorized, upstream_error = _verify_github_token(
        token,
        allowed_user_id=allowed_user_id,
        allowed_login=allowed_login,
        required_scope=required_scope,
    )
    if upstream_error:
        return _response(502, "Bad Gateway")
    if not authorized:
        return _response(403, "Forbidden")

    s3_method = "head_object" if method == "HEAD" else "get_object"
    presigned = _get_s3_client().generate_presigned_url(
        s3_method,
        Params={"Bucket": bucket, "Key": f"fonts/{filename}"},
        ExpiresIn=presign_ttl,
    )
    return _response(302, "", {"Location": presigned})
