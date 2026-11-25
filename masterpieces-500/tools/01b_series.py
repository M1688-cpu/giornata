#!/usr/bin/env python3
"""Step 1b - famous series -> a concrete member painting.

Wikidata models many iconic works as a "painting series" / "group of
paintings" (The Scream, Sunflowers, The Tower of Babel ...) whose own
sitelinks carry the fame, while the individual versions have 1-6 sitelinks.
For every such series (sitelinks >= MIN_SERIES_SL) we add its member paintings
to the candidates, inheriting FAME_FACTOR x the series' sitelinks as "fame".
Selection later keeps at most one member per series.

Input : cache/painters.json, cache/candidates.json
Output: cache/series.json, candidates.json (members merged in, fields
        `fame` and `series`)
"""
from __future__ import annotations

import sys

from common import CACHE, read_json, write_json
from importlib import import_module

c1 = import_module("01_candidates")

SERIES_TYPES = ["Q15727816", "Q18573970", "Q16905563"]  # painting series, group of paintings, cycle of paintings
MIN_SERIES_SL = 18
FAME_FACTOR = 0.6


def series_query(creators: list[str]) -> str:
    cs = " ".join(f"wd:{q}" for q in creators)
    ts = " ".join(f"wd:{t}" for t in SERIES_TYPES)
    return f"""SELECT ?item ?creator ?sl WHERE {{
  VALUES ?creator {{ {cs} }}
  VALUES ?type {{ {ts} }}
  ?item wdt:P170 ?creator ; wikibase:sitelinks ?sl ; wdt:P31 ?type .
  FILTER(?sl >= {MIN_SERIES_SL})
}}"""


def members_query(series: list[str]) -> str:
    ss = " ".join(f"wd:{q}" for q in series)
    ts = " ".join(f"wd:{t}" for t in c1.TYPES)
    return f"""SELECT DISTINCT ?s ?m ?sl WHERE {{
  VALUES ?s {{ {ss} }}
  VALUES ?t {{ {ts} }}
  {{ ?m wdt:P361 ?s }} UNION {{ ?s wdt:P527 ?m }}
  ?m wikibase:sitelinks ?sl ; wdt:P31 ?t .
}}"""


def main() -> None:
    ps = read_json(CACHE / "painters.json")
    order = sorted(ps, key=lambda q: -ps[q]["sl"])
    series: dict[str, dict] = {}
    for i in range(0, len(order), 12):
        for r in c1.sparql(series_query(order[i : i + 12])):
            q = c1.qid(r["item"]["value"])
            s = series.setdefault(q, {"qid": q, "sl": int(r["sl"]["value"]), "creators": [], "members": {}})
            cr = c1.qid(r["creator"]["value"])
            if cr not in s["creators"]:
                s["creators"].append(cr)
    print(f"series items (sitelinks >= {MIN_SERIES_SL}): {len(series)}", flush=True)
    ids = list(series)
    for i in range(0, len(ids), 40):
        for r in c1.sparql(members_query(ids[i : i + 40])):
            series[c1.qid(r["s"]["value"])]["members"][c1.qid(r["m"]["value"])] = int(r["sl"]["value"])
    with_members = {q: s for q, s in series.items() if s["members"]}
    print(f"series with member paintings: {len(with_members)}; members total {sum(len(s['members']) for s in with_members.values())}", flush=True)
    write_json(CACHE / "series.json", series)

    cands = read_json(CACHE / "candidates.json")
    added = 0
    for sq, s in with_members.items():
        fame = round(FAME_FACTOR * s["sl"])
        for m, msl in s["members"].items():
            c = cands.get(m)
            if c is None:
                c = cands[m] = {"qid": m, "creators": list(s["creators"]), "sl": msl, "types": ["Q3305213"]}
                added += 1
            c["series"] = sq
            c["fame"] = max(fame, c["sl"])
    write_json(CACHE / "candidates.json", cands, indent=None)
    print(f"candidates now {len(cands)} (+{added} series members)", flush=True)


if __name__ == "__main__":
    main()
