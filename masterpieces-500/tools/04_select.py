#!/usr/bin/env python3
"""Step 4 - choose the 500 works and one image option for each.

Ranking: sitelinks (fame proxy), after the rights gate of step 3, with a
per-artist cap so that a handful of superstars do not fill the collection.
Image choice per work: an institution image (tier 1, explicit CC0 / PDM) wins
unless a Commons image is clearly larger (see choose_option).

Input : cache/enriched.json, cache/creators.json, cache/resolved.json
Output: cache/selection.json, and a printed coverage report.

Usage: 04_select.py [TARGET=500] [CAP_PER_ARTIST=14]
"""
from __future__ import annotations

import collections
import sys

from common import CACHE, read_json, write_json

MIN_TIER1_LONG = 3000    # an institution image must be at least this wide ...
TIER1_KEEP_RATIO = 0.75  # ... and at least this fraction of the best alternative
MIN_LONG = 2400
MAX_WORK_YEAR_SELECT = 1929  # one year of margin under the 1930 gate of step 3 (publication date may lag creation)
ZH_FREE_FAME = 22            # works without any Chinese label are admitted only when this famous
ZH_KEYS = ("zh-hans", "zh-cn", "zh-sg", "zh", "zh-hant", "zh-tw", "zh-hk")
BLOCK_QIDS = {"Q105612511"}  # Rubens, Descent from the Cross: central panel (same painting as Q2667782)
SERIES_PREFER = {"Q471379": "Q18891156"}  # The Scream: the 1893 version in Nasjonalmuseet


def choose_option(options: list[dict]) -> dict | None:
    # upload.wikimedia.org answers originals above ~1 MB with HTTP 429 for a generic client: never plan on them
    good = [o for o in options if o.get("eff_long") and o["eff_long"] >= MIN_LONG and not o.get("restrictions")
            and o["fetch"]["mode"] != "commons-original"]
    if not good:
        return None
    best = max(o["eff_long"] for o in good)
    t1 = [o for o in good if o["tier"] == 1 and o["eff_long"] >= MIN_TIER1_LONG]
    if t1:
        t = max(t1, key=lambda o: o["eff_long"])
        if t["eff_long"] >= TIER1_KEEP_RATIO * best:
            return t
    return max(good, key=lambda o: (o["eff_long"], o["tier"] == 1))


def main() -> None:
    target = int(sys.argv[1]) if len(sys.argv) > 1 else 500
    cap = int(sys.argv[2]) if len(sys.argv) > 2 else 14
    items = read_json(CACHE / "enriched.json")
    CR = read_json(CACHE / "creators.json")
    resolved = read_json(CACHE / "resolved.json")

    pool = []
    for q, r in resolved.items():
        if not r["eligible"] or q not in items or q in BLOCK_QIDS:
            continue
        o = choose_option(r["options"])
        if not o:
            continue
        it = items[q]
        fame_q = it.get("fame") or it["sl"]
        if r["year"] is not None and r["year"] > MAX_WORK_YEAR_SELECT:
            continue
        has_zh = any(it["labels"].get(k) for k in ZH_KEYS)
        if not has_zh and fame_q < ZH_FREE_FAME:
            continue
        pool.append({"qid": q, "sl": it["sl"], "fame": it.get("fame") or it["sl"], "series": it.get("series"),
                     "creator": it["creators"][0], "year": r["year"], "option": o,
                     "alternatives": [a for a in r["options"] if a is not o]})

    # one member per series: the preferred version, else the most cited, then the largest image
    by_series: dict[str, list] = collections.defaultdict(list)
    for p in pool:
        if p["series"]:
            by_series[p["series"]].append(p)
    drop = set()
    for sq, group in by_series.items():
        want = SERIES_PREFER.get(sq)
        keep = next((g for g in group if g["qid"] == want), None) or max(
            group, key=lambda g: (g["sl"], g["option"]["tier"] == 1, g["option"]["eff_long"]))
        drop.update(g["qid"] for g in group if g is not keep)
    pool = [p for p in pool if p["qid"] not in drop]
    pool.sort(key=lambda p: (-p["fame"], p["qid"]))
    print(f"eligible pool: {len(pool)} works ({len(drop)} extra series members dropped)")

    def pick(cap_n):
        per = collections.Counter()
        out = []
        for p in pool:
            if per[p["creator"]] >= cap_n:
                continue
            per[p["creator"]] += 1
            out.append(p)
            if len(out) == target:
                break
        return out

    chosen = pick(cap)
    c = cap
    while len(chosen) < target and c < 60:
        c += 1
        chosen = pick(c)
    print(f"per-artist cap {c}: {len(chosen)} works selected (target {target})")
    write_json(CACHE / "selection.json", chosen, indent=None)

    # ---- coverage report
    def lab(q, lang="en"):
        L = CR.get(q, {}).get("labels", {})
        return L.get(lang) or next(iter(L.values()), q)

    inst = collections.Counter(p["option"]["inst"] for p in chosen)
    tier = collections.Counter(p["option"]["tier"] for p in chosen)
    print("by source:", dict(inst), "| tier1 =", tier[1], "tier2 =", tier[2])
    longs = sorted(p["option"]["eff_long"] for p in chosen)
    print("planned long edge px: min %d  p25 %d  median %d  p75 %d  max %d" % (
        longs[0], longs[len(longs) // 4], longs[len(longs) // 2], longs[3 * len(longs) // 4], longs[-1]))
    eras = collections.Counter()
    for p in chosen:
        y = p["year"]
        eras[(y // 100 + 1) if y and y > 0 else 0] += 1
    print("by century:", dict(sorted(eras.items())))
    per = collections.Counter(p["creator"] for p in chosen)
    print("artists:", len(per))
    print("top artists:", [(lab(q), n) for q, n in per.most_common(12)])
    print("fame range: %d .. %d" % (chosen[-1]["fame"], chosen[0]["fame"]))


if __name__ == "__main__":
    main()
