#!/usr/bin/env python3
"""Step 4d - drop downloaded files whose work is no longer in the selection, and
files whose name changed, so import/ always mirrors cache/selection.json + names.json.
Run after 04b and before 05_download.py when the selection was rebuilt."""
from __future__ import annotations

import os

from common import CACHE, ROOT, read_json, write_json


def main() -> None:
    sel = {e["qid"] for e in read_json(CACHE / "selection.json")}
    names = read_json(CACHE / "names.json")
    path = CACHE / "downloads.json"
    dl = read_json(path) if path.exists() else {}
    removed = renamed = 0
    for q in list(dl):
        f = ROOT / dl[q]["file"]
        want = ROOT / "import" / names[q]["bucket"] / (names[q]["stem"] + ".jpg") if q in sel and q in names else None
        if want is None:
            f.unlink(missing_ok=True)
            del dl[q]
            removed += 1
        elif f != want:
            want.parent.mkdir(parents=True, exist_ok=True)
            if f.exists():
                f.replace(want)
                dl[q]["file"] = str(want.relative_to(ROOT))
                renamed += 1
            else:
                del dl[q]
                removed += 1
    # stray files that are not recorded
    known = {ROOT / v["file"] for v in dl.values()}
    stray = 0
    for dirpath, _, files in os.walk(ROOT / "import"):
        for n in files:
            p = os.path.join(dirpath, n)
            if pathlib_path(p) not in known:
                os.remove(p)
                stray += 1
    for dirpath, dirs, files in os.walk(ROOT / "import", topdown=False):
        if not os.listdir(dirpath) and dirpath != str(ROOT / "import"):
            os.rmdir(dirpath)
    write_json(path, dl, indent=None)
    print(f"pruned: {removed} removed, {renamed} renamed, {stray} stray files; {len(dl)} downloads kept")


def pathlib_path(p):
    import pathlib
    return pathlib.Path(p)


if __name__ == "__main__":
    main()
