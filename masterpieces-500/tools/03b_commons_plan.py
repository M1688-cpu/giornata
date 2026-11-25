#!/usr/bin/env python3
"""Step 3b - re-plan Commons options after the switch to thumbnails.

resolved.json was built when the plan was "original if <= 40 MB". Recompute
fetch + eff_long of every Commons option from the stored size and mime (no
network), and drop options carrying a Restrictions tag.
"""
from __future__ import annotations

from common import CACHE, read_json, write_json
import sources as S


def main() -> None:
    res = read_json(CACHE / "resolved.json")
    changed = dropped = 0
    for q, r in res.items():
        keep = []
        for o in r["options"]:
            if o["inst"] == "commons":
                if o.get("restrictions"):
                    dropped += 1
                    continue
                fetch, eff = S.commons_plan(o["source_id"], o.get("w"), o.get("h"), o.get("mime"), o.get("orig_bytes"))
                if fetch != o["fetch"] or eff != o["eff_long"]:
                    changed += 1
                o["fetch"], o["eff_long"] = fetch, eff
            keep.append(o)
        r["options"] = keep
        usable = any((o.get("eff_long") or 0) >= 2400 for o in keep)
        if r["eligible"] and not usable:
            r["eligible"], r["reason"] = False, "no lawful image >= 2400 px"
        elif not r["eligible"] and usable and r["reason"].startswith("no lawful image"):
            r["eligible"], r["reason"] = True, ""
    write_json(CACHE / "resolved.json", res, indent=None)
    print(f"re-planned {changed} Commons options, dropped {dropped} restricted ones")


if __name__ == "__main__":
    main()
