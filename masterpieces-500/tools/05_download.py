#!/usr/bin/env python3
"""Step 5 - download the selected images and write the importable folder.

Input : cache/selection.json, cache/names.json
Output: import/<bucket>/<name>.jpg   cache/downloads.json   (cache/raw/ is scratch)

Rules
  * A JPEG that is already within CAP on the long edge is kept byte-for-byte.
  * TIFF / PNG sources and oversized JPEGs are converted with `sips`
    (JPEG quality 92, embedded colour profile kept, downscaled only when the
    long edge exceeds CAP). Nothing is ever upscaled.
  * Every file is verified (JPEG markers, decodable by sips, size matches).
  * Resumable: finished works are skipped.

Usage: 05_download.py [--only QID,QID] [--limit N]
"""
from __future__ import annotations

import concurrent.futures as cf
import hashlib
import pathlib
import shutil
import subprocess
import sys
import threading
import urllib.parse

from common import CACHE, ROOT, HttpError, download, read_json, write_json
import sources as S

CAP = S.CAP
IMPORT = ROOT / "import"
RAW = CACHE / "raw"
JPEG_Q = "92"

_sems: dict[str, threading.Semaphore] = {}
_sem_lock = threading.Lock()
SEM_N = {"thumb.wikimedia.org": 3, "upload.wikimedia.org": 1, "commons.wikimedia.org": 1}


def sem_for(url: str) -> threading.Semaphore:
    host = urllib.parse.urlsplit(url).netloc
    key = host
    with _sem_lock:
        if key not in _sems:
            _sems[key] = threading.Semaphore(SEM_N.get(key, 3))
        return _sems[key]


def sniff(path: pathlib.Path) -> str:
    h = path.read_bytes()[:16] if path.stat().st_size >= 16 else b""
    if h[:3] == b"\xff\xd8\xff":
        return "jpeg"
    if h[:4] == b"\x89PNG":
        return "png"
    if h[:4] in (b"II*\x00", b"MM\x00*"):
        return "tiff"
    if h[:4] == b"RIFF" and h[8:12] == b"WEBP":
        return "webp"
    return "unknown"


def sips_dims(path: pathlib.Path):
    r = subprocess.run(
        ["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(path)],
        capture_output=True, text=True, timeout=120,
    )
    w = h = None
    for line in r.stdout.splitlines():
        line = line.strip()
        if line.startswith("pixelWidth"):
            w = int(line.split(":")[1])
        elif line.startswith("pixelHeight"):
            h = int(line.split(":")[1])
    return w, h


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def jpeg_ok(path: pathlib.Path) -> bool:
    """Start/end markers present and sips can read the header."""
    size = path.stat().st_size
    if size < 10_000:
        return False
    with open(path, "rb") as f:
        head = f.read(3)
        f.seek(max(0, size - 4096))
        tail = f.read()
    if head != b"\xff\xd8\xff" or b"\xff\xd9" not in tail:
        return False
    w, h = sips_dims(path)
    return bool(w and h)


def decodes(path: pathlib.Path, tmp: pathlib.Path) -> bool:
    """Full decode through sips (writes a 256 px copy to tmp)."""
    r = subprocess.run(
        ["sips", "-s", "format", "jpeg", "--resampleHeightWidthMax", "256", str(path), "--out", str(tmp)],
        capture_output=True, text=True, timeout=300,
    )
    ok = r.returncode == 0 and tmp.exists() and tmp.stat().st_size > 1000
    if tmp.exists():
        tmp.unlink()
    return ok


def to_jpeg(src: pathlib.Path, dst: pathlib.Path, w: int, h: int) -> None:
    cmd = ["sips", "-s", "format", "jpeg", "-s", "formatOptions", JPEG_Q]
    if max(w, h) > CAP:
        cmd += ["--resampleHeightWidthMax", str(CAP)]
    cmd += [str(src), "--out", str(dst)]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
    if r.returncode != 0 or not dst.exists():
        raise RuntimeError(f"sips failed: {r.stderr.strip() or r.stdout.strip()}")


def process_option(entry: dict, opt: dict, names: dict) -> dict:
    f = opt["fetch"]
    key = entry["qid"]
    nm = names[key]
    final = IMPORT / nm["bucket"] / (nm["stem"] + ".jpg")
    final.parent.mkdir(parents=True, exist_ok=True)
    ext = f.get("ext") or "jpg"
    raw = RAW / f"{key}.{ext}"
    raw.parent.mkdir(parents=True, exist_ok=True)

    with sem_for(f["url"]):
        nbytes, raw_sha, hdrs = download(f["url"], raw)
    fmt = sniff(raw)
    if fmt == "unknown":
        raise RuntimeError(f"not an image (first bytes {raw.read_bytes()[:16]!r})")
    w, h = sips_dims(raw)
    if not (w and h):
        raise RuntimeError("cannot read dimensions")

    processing = "none"
    if fmt == "jpeg" and max(w, h) <= CAP:
        if not jpeg_ok(raw):
            raise RuntimeError("downloaded JPEG failed integrity check")
        shutil.move(str(raw), str(final))
    else:
        tmp = final.with_name(final.name + ".tmp.jpg")
        to_jpeg(raw, tmp, w, h)
        tmp.replace(final)
        parts = []
        if fmt != "jpeg":
            parts.append(f"{fmt}->jpeg q{JPEG_Q}")
        elif True:
            parts.append(f"re-encoded jpeg q{JPEG_Q}")
        if max(w, h) > CAP:
            parts.append(f"downscaled to {CAP}px long edge")
        processing = "; ".join(parts)
        raw.unlink(missing_ok=True)

    if not jpeg_ok(final) or not decodes(final, final.with_name(final.name + ".chk.jpg")):
        final.unlink(missing_ok=True)
        raise RuntimeError("final file failed verification")
    fw, fh = sips_dims(final)
    return {
        "key": key,
        "file": str(final.relative_to(ROOT)),
        "source_url": f["url"],
        "source_bytes": nbytes,
        "source_sha256": raw_sha,
        "source_format": fmt,
        "source_w": w,
        "source_h": h,
        "processing": processing,
        "file_bytes": final.stat().st_size,
        "file_sha256": sha256_file(final),
        "file_w": fw,
        "file_h": fh,
    }


def process(entry: dict, names: dict) -> dict:
    """Try the chosen option, then the alternatives from largest to smallest."""
    options = [entry["option"]] + sorted(entry.get("alternatives", []), key=lambda o: -(o.get("eff_long") or 0))
    options = [o for o in options if (o.get("eff_long") or 0) >= 2400 and not o.get("restrictions")]
    last: Exception | None = None
    for opt in options:
        try:
            rec = process_option(entry, opt, names)
            rec["option"] = {k: opt[k] for k in ("tier", "inst", "inst_name", "source_id", "page", "license",
                                                  "license_url", "retrieved")}
            rec["fallback"] = opt is not entry["option"]
            return rec
        except (HttpError, RuntimeError, OSError, subprocess.SubprocessError) as ex:
            last = ex
    raise last if last else RuntimeError("no usable option")


def main() -> None:
    args = sys.argv[1:]
    only = None
    limit = None
    if "--only" in args:
        only = set(args[args.index("--only") + 1].split(","))
    if "--limit" in args:
        limit = int(args[args.index("--limit") + 1])
    sel = read_json(CACHE / "selection.json")
    names = read_json(CACHE / "names.json")
    path = CACHE / "downloads.json"
    done = read_json(path) if path.exists() else {}
    todo = [e for e in sel if e["qid"] not in done and (only is None or e["qid"] in only)]
    # keep files that exist from an interrupted run only if recorded; otherwise redo
    if limit:
        todo = todo[:limit]
    print(f"{len(todo)} to download, {len(done)} already done", flush=True)
    lock = threading.Lock()
    fails: dict[str, str] = {}
    n = 0

    def work(e):
        try:
            return e["qid"], process(e, names), None
        except (HttpError, RuntimeError, OSError, subprocess.SubprocessError) as ex:
            return e["qid"], None, f"{type(ex).__name__}: {ex}"

    def host_of(e):
        return urllib.parse.urlsplit(e["option"]["fetch"]["url"]).netloc

    # originals on upload.wikimedia.org are throttled: give them their own single worker so
    # they cannot starve the fast downloads
    slow = [e for e in todo if host_of(e) == "upload.wikimedia.org"]
    fast = [e for e in todo if host_of(e) != "upload.wikimedia.org"]
    print(f"  {len(fast)} fast + {len(slow)} throttled-host downloads", flush=True)

    def collect(futs):
        nonlocal n
        for fu in cf.as_completed(futs):
            q, rec, err = fu.result()
            with lock:
                n += 1
                if rec:
                    done[q] = rec
                else:
                    fails[q] = err
                    print(f"  FAIL {q}: {err}", flush=True)
                if n % 10 == 0 or n == len(todo):
                    write_json(path, done, indent=None)
                    print(f"  {n}/{len(todo)}  ok={len(done)}  failed={len(fails)}", flush=True)

    with cf.ThreadPoolExecutor(max_workers=5) as ex_fast, cf.ThreadPoolExecutor(max_workers=1) as ex_slow:
        futs = [ex_fast.submit(work, e) for e in fast] + [ex_slow.submit(work, e) for e in slow]
        collect(futs)
    write_json(path, done, indent=None)
    write_json(CACHE / "download_failures.json", fails)
    print(f"finished: {len(done)} ok, {len(fails)} failed", flush=True)


if __name__ == "__main__":
    main()
