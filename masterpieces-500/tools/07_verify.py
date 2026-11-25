#!/usr/bin/env python3
"""Step 7 - verify import/ against manifest.json and simulate Giornata's folder scan.

Self-contained on purpose: it reads downloaded files, so run it isolated:
    python3 -I tools/07_verify.py

Checks
  scan     the same walk and header sniffing as lib/data/import_service.dart
           (skip dot-files and package folders, extension filter, magic bytes)
  files    JPEG start/end markers, readable by sips, short edge >= 400 px
  hashes   SHA-256 unique across the folder (the importer skips duplicates) and
           equal to the manifest
  names    unique after Unicode normalisation + case folding, <= 255 bytes,
           no "/" or ":", no leading dot or space
  manifest every artwork has a title, a source record URL, a licence and a file
"""
from __future__ import annotations

import collections
import concurrent.futures as cf
import hashlib
import json
import pathlib
import statistics
import subprocess
import sys
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
IMPORT = ROOT / "import"
EXTS = {"jpg", "jpeg", "png", "heic", "heif", "webp", "tif", "tiff"}
SKIP_DIR_SUFFIX = (".photoslibrary", ".app", ".bundle", ".framework", ".lrlibrary", ".xcassets")
MIN_SHORT = 400


def sniff(head: bytes) -> bool:
    """Port of sniffBytes() in import_service.dart."""
    if len(head) < 12:
        return False
    if head[:3] == b"\xff\xd8\xff" or head[:4] == b"\x89PNG":
        return True
    if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        return True
    if head[:4] in (b"II*\x00", b"MM\x00*"):
        return True
    if head[4:8] == b"ftyp":
        return head[8:12].decode("latin-1") in {"heic", "heix", "hevc", "hevx", "heim", "heis", "mif1", "msf1", "heif", "avif"}
    return False


def scan(root: pathlib.Path):
    files, skipped = [], 0
    for dirpath, dirnames, filenames in __import__("os").walk(root):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith(".") and not d.lower().endswith(SKIP_DIR_SUFFIX)
                             and d not in ("__MACOSX", "$RECYCLE.BIN"))
        for n in sorted(filenames):
            if n.startswith("."):
                continue
            ext = n.rsplit(".", 1)[-1].lower() if "." in n else ""
            p = pathlib.Path(dirpath) / n
            with open(p, "rb") as f:
                ok = ext in EXTS and sniff(f.read(16))
            if ok:
                files.append(p)
            else:
                skipped += 1
    return sorted(files), skipped


def sips_dims(p: pathlib.Path):
    r = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(p)], capture_output=True, text=True, timeout=120)
    w = h = None
    for line in r.stdout.splitlines():
        line = line.strip()
        if line.startswith("pixelWidth"):
            w = int(line.split(":")[1])
        elif line.startswith("pixelHeight"):
            h = int(line.split(":")[1])
    return w, h


def inspect(p: pathlib.Path):
    size = p.stat().st_size
    with open(p, "rb") as f:
        head = f.read(3)
        f.seek(max(0, size - 4096))
        tail = f.read()
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    w, hh = sips_dims(p)
    return {"path": p, "bytes": size, "sha256": h.hexdigest(), "w": w, "h": hh,
            "soi": head == b"\xff\xd8\xff", "eoi": b"\xff\xd9" in tail}


def main() -> int:
    problems: list[str] = []
    manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    arts = {a["id"]: a for a in manifest["artworks"]}
    assets = {a["artwork_id"]: a for a in manifest["assets"]}

    files, skipped = scan(IMPORT)
    print(f"scan: {len(files)} importable files, {skipped} skipped, manifest {len(arts)} artworks")
    if skipped:
        problems.append(f"scan skipped {skipped} files")
    if len(files) != len(arts):
        problems.append(f"file count {len(files)} != manifest {len(arts)}")

    with cf.ThreadPoolExecutor(max_workers=6) as ex:
        info = list(ex.map(inspect, files))

    # files
    for i in info:
        rel = i["path"].relative_to(ROOT)
        if not (i["soi"] and i["eoi"]):
            problems.append(f"bad JPEG markers: {rel}")
        if not (i["w"] and i["h"]):
            problems.append(f"unreadable by sips: {rel}")
        elif min(i["w"], i["h"]) < MIN_SHORT:
            problems.append(f"short edge < {MIN_SHORT}: {rel} ({i['w']}x{i['h']})")
        if i["bytes"] < 50_000:
            problems.append(f"suspiciously small: {rel} ({i['bytes']} bytes)")

    # hashes
    by_hash = collections.defaultdict(list)
    for i in info:
        by_hash[i["sha256"]].append(i["path"].name)
    for h, names in by_hash.items():
        if len(names) > 1:
            problems.append(f"duplicate content {h[:12]}: {names}")

    # names
    seen = collections.defaultdict(list)
    for i in info:
        n = i["path"].name
        seen[unicodedata.normalize("NFC", n).casefold()].append(n)
        if len(n.encode("utf-8")) > 255:
            problems.append(f"name too long: {n}")
        if "/" in n or ":" in n or n[0] in ". ":
            problems.append(f"bad name: {n}")
    for k, v in seen.items():
        if len(v) > 1:
            problems.append(f"name clash after normalisation: {v}")

    # manifest <-> files
    path_to_asset = {a["path"]: a for a in manifest["assets"]}
    for i in info:
        rel = str(i["path"].relative_to(ROOT))
        a = path_to_asset.get(rel)
        if not a:
            problems.append(f"file not in manifest: {rel}")
            continue
        if a["sha256"] != i["sha256"] or a["bytes"] != i["bytes"] or (a["width"], a["height"]) != (i["w"], i["h"]):
            problems.append(f"manifest mismatch: {rel}")
    for aid, art in arts.items():
        a = assets.get(aid)
        if not a or not (ROOT / a["path"]).exists():
            problems.append(f"manifest entry without file: {aid}")
            continue
        if not (art.get("title_zh") or art.get("title_en")):
            problems.append(f"no title: {aid}")
        if not (a.get("source_record") and a.get("license") and a.get("source_url")):
            problems.append(f"missing provenance/licence: {aid}")

    # stats
    longs = sorted(max(i["w"], i["h"]) for i in info if i["w"])
    total = sum(i["bytes"] for i in info)
    if longs:
        print("long edge px: min %d  p25 %d  median %d  p75 %d  max %d" % (
            longs[0], longs[len(longs) // 4], int(statistics.median(longs)), longs[3 * len(longs) // 4], longs[-1]))
        print("  >= 3840: %d   >= 3000: %d   < 3000: %d" % (
            sum(l >= 3840 for l in longs), sum(l >= 3000 for l in longs), sum(l < 3000 for l in longs)))
    print(f"total size: {total / 1e9:.2f} GB, mean {total / max(1, len(info)) / 1e6:.1f} MB per file")
    src = collections.Counter(a["source_institution"] for a in manifest["assets"])
    print("by source:", dict(src))
    print("by folder:", dict(collections.Counter(i["path"].parent.name for i in info)))
    if problems:
        print(f"\nFAIL: {len(problems)} problem(s)")
        for p in problems[:60]:
            print("  -", p)
        return 1
    print("\nPASS: every check is clean")
    return 0


if __name__ == "__main__":
    sys.exit(main())
