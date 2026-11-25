#!/usr/bin/env python3
"""Step 4c - real date ranges for the selected works.

Wikidata stores some inceptions with century precision (value 1900 = "19th
century") and keeps the true range in the earliest/latest-date qualifiers.
This reads precision and qualifiers for the selected works, rewrites each
selection entry's `year` to the start year and adds `year_end`, and keeps the
original value as `year_raw`. It also re-checks the rights gate on the end year.

Input : cache/selection.json      Output: selection.json updated, cache/dates.json
"""
from __future__ import annotations

import sys
import urllib.parse

from common import CACHE, get_json, read_json, write_json

ENDPOINT = "https://query.wikidata.org/sparql"
MAX_END = 1929


def sparql(q):
    body = urllib.parse.urlencode({"query": q}).encode()
    return get_json(ENDPOINT, data=body, headers={"Accept": "application/sparql-results+json",
                    "Content-Type": "application/x-www-form-urlencoded"}, timeout=85, retries=3)["results"]["bindings"]


def yr(lit: str):
    if not lit:
        return None
    neg = lit.startswith("-")
    try:
        y = int(lit.lstrip("+-")[:4])
    except ValueError:
        return None
    return -y if neg else y


def main() -> None:
    sel = read_json(CACHE / "selection.json")
    ids = [e["qid"] for e in sel]
    stm: dict[str, list] = {q: [] for q in ids}
    for i in range(0, len(ids), 80):
        vals = " ".join(f"wd:{q}" for q in ids[i : i + 80])
        q = f"""SELECT ?item ?t ?prec ?early ?late WHERE {{
  VALUES ?item {{ {vals} }}
  ?item p:P571 ?st . ?st wikibase:rank ?rank . FILTER(?rank != wikibase:DeprecatedRank)
  ?st psv:P571 ?v . ?v wikibase:timeValue ?t ; wikibase:timePrecision ?prec .
  OPTIONAL {{ ?st pq:P1319 ?early }} OPTIONAL {{ ?st pq:P1326 ?late }}
}}"""
        for r in sparql(q):
            g = lambda k: r.get(k, {}).get("value")
            stm[g("item").rsplit("/", 1)[1]].append((yr(g("t")), int(g("prec")), yr(g("early")), yr(g("late"))))
    out, bad = {}, []
    for e in sel:
        cands = []
        for t, prec, early, late in stm[e["qid"]]:
            if t is None:
                continue
            if early is not None or late is not None:
                lo, hi = (early if early is not None else late), (late if late is not None else early)
            elif prec >= 9:
                lo = hi = t
            elif prec == 8:
                lo, hi = t, t + 9
            else:  # century (or coarser) without qualifiers
                lo, hi = t - 99, t
            cands.append((hi - lo, lo, hi))
        if cands:
            _, lo, hi = min(cands)  # the narrowest statement
        else:
            lo = hi = e["year"]
        out[e["qid"]] = {"start": lo, "end": hi, "raw": e["year"]}
        e["year_raw"] = e["year"]
        e["year"], e["year_end"] = lo, hi
        if hi is not None and hi > MAX_END:
            bad.append((e["qid"], lo, hi))
    write_json(CACHE / "dates.json", out)
    write_json(CACHE / "selection.json", sel, indent=None)
    fixed = sum(1 for e in sel if e["year"] != e["year_raw"])
    print(f"dates: {len(sel)} works, {fixed} corrected from a coarse value; end year > {MAX_END}: {bad}")


if __name__ == "__main__":
    main()
