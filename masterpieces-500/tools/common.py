#!/usr/bin/env python3
"""Shared helpers for the masterpieces-500 pipeline: paths, polite cached HTTP.

Only the standard library is used. Requests carry a generic client name (no
project or personal details) and are throttled per host.
"""
from __future__ import annotations

import hashlib
import http.client
import json
import pathlib
import random
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
CACHE = ROOT / "cache"
HTTP_CACHE = CACHE / "http"
UA = "OpenArtFetcher/1.0 (personal non-commercial script)"

# Minimum seconds between two requests to the same host.
MIN_INTERVAL = {
    "query.wikidata.org": 1.5,
    "www.wikidata.org": 0.25,
    "commons.wikimedia.org": 1.0,
    "upload.wikimedia.org": 1.0,
    "thumb.wikimedia.org": 0.3,
    "collectionapi.metmuseum.org": 0.15,
    "api.artic.edu": 0.2,
    "openaccess-api.clevelandart.org": 0.2,
}
DEFAULT_INTERVAL = 0.1

_last: dict[str, float] = {}
_lock = threading.Lock()


def _throttle(host: str) -> None:
    gap = MIN_INTERVAL.get(host, DEFAULT_INTERVAL)
    with _lock:
        now = time.monotonic()
        wait = _last.get(host, 0.0) + gap - now
        if wait > 0:
            _last[host] = now + wait
        else:
            _last[host] = now
    if wait > 0:
        time.sleep(wait)


class HttpError(Exception):
    def __init__(self, status: int, url: str, body: bytes = b""):
        super().__init__(f"HTTP {status} for {url}")
        self.status = status
        self.url = url
        self.body = body


def _headers_for(url: str, extra: dict | None) -> dict:
    host = urllib.parse.urlsplit(url).netloc
    h = {"User-Agent": UA, "Accept": "*/*"}
    if host.endswith("artic.edu"):
        h["AIC-User-Agent"] = UA  # the AIC API refuses requests without it
    if extra:
        h.update(extra)
    return h


def request(
    url: str,
    *,
    data: bytes | None = None,
    headers: dict | None = None,
    timeout: float = 90,
    retries: int = 5,
    method: str | None = None,
    max_read: int | None = None,
) -> tuple[int, dict, bytes]:
    """Fetch a URL with retry/backoff on 429 and 5xx.

    Returns (status, lower-cased headers, body). `max_read` stops reading the
    body after that many bytes (used for header probes).
    """
    host = urllib.parse.urlsplit(url).netloc
    last_err: Exception | None = None
    for attempt in range(retries):
        _throttle(host)
        req = urllib.request.Request(
            url, data=data, headers=_headers_for(url, headers), method=method
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                hdrs = {k.lower(): v for k, v in r.headers.items()}
                body = r.read(max_read) if max_read else r.read()
                return r.status, hdrs, body
        except urllib.error.HTTPError as e:
            body = e.read() if hasattr(e, "read") else b""
            if e.code in (429, 500, 502, 503, 504):
                retry_after = e.headers.get("Retry-After") if e.headers else None
                delay = float(retry_after) if retry_after and retry_after.isdigit() else 2 ** attempt * 2
                time.sleep(min(delay, 90) + random.random())
                last_err = HttpError(e.code, url, body)
                continue
            raise HttpError(e.code, url, body)
        except (urllib.error.URLError, TimeoutError, ConnectionError, http.client.HTTPException) as e:
            last_err = e
            time.sleep(2 ** attempt + random.random())
    raise last_err if last_err else RuntimeError(f"failed: {url}")


def get_json(
    url: str,
    *,
    data: bytes | None = None,
    headers: dict | None = None,
    cache: bool = True,
    timeout: float = 90,
    retries: int = 5,
):
    """GET/POST JSON with an on-disk cache keyed by URL + body."""
    key = hashlib.sha1(url.encode() + b"\0" + (data or b"")).hexdigest()
    path = HTTP_CACHE / f"{key}.json"
    if cache and path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    obj = None
    for attempt in range(retries):
        _, _, body = request(url, data=data, headers=headers, timeout=timeout, retries=retries)
        try:
            obj = json.loads(body.decode("utf-8"))
            break
        except (json.JSONDecodeError, UnicodeDecodeError):  # truncated stream: ask again
            if attempt == retries - 1:
                raise
            time.sleep(2 ** attempt + random.random())
    if cache:
        HTTP_CACHE.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(obj, ensure_ascii=False), encoding="utf-8")
    return obj


def download(
    url: str,
    dest: pathlib.Path,
    *,
    headers: dict | None = None,
    timeout: float = 300,
    retries: int = 4,
) -> tuple[int, str, dict]:
    """Stream a URL to `dest` (via dest.part). Returns (bytes, sha256, headers).

    Verifies Content-Length when the server sends one.
    """
    host = urllib.parse.urlsplit(url).netloc
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    last_err: Exception | None = None
    for attempt in range(retries):
        _throttle(host)
        req = urllib.request.Request(url, headers=_headers_for(url, headers))
        try:
            h = hashlib.sha256()
            size = 0
            with urllib.request.urlopen(req, timeout=timeout) as r, open(part, "wb") as f:
                hdrs = {k.lower(): v for k, v in r.headers.items()}
                while True:
                    chunk = r.read(1 << 20)
                    if not chunk:
                        break
                    f.write(chunk)
                    h.update(chunk)
                    size += len(chunk)
            want = hdrs.get("content-length")
            if want and want.isdigit() and int(want) != size and "content-encoding" not in hdrs:
                raise IOError(f"short read: got {size} of {want} bytes")
            part.replace(dest)
            return size, h.hexdigest(), hdrs
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504):
                ra = e.headers.get("Retry-After") if e.headers else None
                time.sleep(min(float(ra) if ra and ra.isdigit() else 2 ** attempt * 3, 120) + random.random())
                last_err = HttpError(e.code, url)
                continue
            raise HttpError(e.code, url, e.read() if hasattr(e, "read") else b"")
        except (urllib.error.URLError, TimeoutError, ConnectionError, IOError, http.client.HTTPException) as e:
            last_err = e
            time.sleep(2 ** attempt * 2 + random.random())
        finally:
            if part.exists() and not dest.exists():
                try:
                    part.unlink()
                except OSError:
                    pass
    raise last_err if last_err else RuntimeError(f"download failed: {url}")


def qs(base: str, params: dict) -> str:
    return base + ("&" if "?" in base else "?") + urllib.parse.urlencode(params, doseq=True)


def write_json(path: pathlib.Path, obj, indent: int | None = 1) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=indent), encoding="utf-8")


def read_json(path: pathlib.Path):
    return json.loads(path.read_text(encoding="utf-8"))
