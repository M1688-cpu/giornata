#!/usr/bin/env python3
"""Step 3 - eligibility and lawful image options for each candidate, in fame order.

Input : cache/enriched.json, cache/creators.json
Output: cache/resolved.json  {qid: {year, eligible, reason, options[...]}}
Resumable: items already present are skipped (delete the file to start over).

Usage: 03_resolve.py [LIMIT]   (LIMIT = how many of the ranked items to resolve)
"""
from __future__ import annotations

import concurrent.futures as cf
import math
import sys
import threading

from common import CACHE, read_json, write_json
import sources as S

MAX_WORK_YEAR = 1930     # US public domain (published before 1931)
SAFE_DEATH_YEAR = 1900   # undated works: the painter must have died by then
MIN_LONG = 2400          # below this an image is not "high resolution"
COLL = {"Q160236": "met", "Q239303": "aic", "Q214867": "nga", "Q657415": "cma", "Q190804": "rijks"}


def norm_acc(s):
    return "".join(str(s or "").split()).lower()


def accession_ok(o: dict, it: dict) -> bool:
    """Guard against a wrong museum ID: accession numbers must agree when both are known."""
    invs = {norm_acc(x) for x in it.get("invs", [])}
    acc = norm_acc(o.get("accession"))
    return (not invs) or (not acc) or acc in invs


def aspect_ok(o: dict, it: dict) -> bool:
    if "Q3305213" not in it.get("types", []):
        return True
    hs = [x for x in it.get("h", []) if x]
    ws = [x for x in it.get("w", []) if x]
    if not (hs and ws and o.get("w") and o.get("h")):
        return True
    h, w = hs[0], ws[0]
    return abs(math.log((o["w"] / o["h"]) / (w / h))) <= math.log(1.18)


def resolve(it: dict, CR: dict) -> dict:
    years = [y for y in it.get("inc", []) if isinstance(y, int) and y > 0]
    year = min(years) if years else None
    died = [CR[c]["died"] for c in it["creators"] if c in CR and CR[c].get("died") is not None]
    died = max(died) if died else None
    out = {"year": year, "eligible": False, "reason": "", "options": []}
    if year is not None and year > MAX_WORK_YEAR:
        out["reason"] = f"dated {year} (> {MAX_WORK_YEAR})"
        return out
    undated_safe = year is None and died is not None and died <= SAFE_DEATH_YEAR

    opts: list[dict] = []
    seen = set()

    def add(o, check_acc=True):
        if not o:
            return
        key = (o["inst"], o["source_id"])
        if key in seen:
            return
        seen.add(key)
        if check_acc and not accession_ok(o, it):
            return
        if not aspect_ok(o, it):
            return
        opts.append(o)

    colls = {COLL[c] for c in it.get("colls", []) if c in COLL}
    invs = it.get("invs", [])

    for oid in it.get("met", [])[:2]:
        add(S.met_by_id(oid))
    for aid in it.get("aic", [])[:2]:
        add(S.aic_by_id(aid))
    for cid in it.get("cma", [])[:2]:
        add(S.cma_by_id(cid))
    add(S.nga_lookup(qid=it["qid"], nga_id=(it.get("nga") or [None])[0]))
    if "aic" in colls and not it.get("aic"):
        for inv in invs[:2]:
            add(S.aic_by_ref(inv))
    if "cma" in colls and not it.get("cma"):
        for inv in invs[:2]:
            add(S.cma_by_accession(inv))
    if "nga" in colls:
        for inv in invs[:2]:
            add(S.nga_lookup(accession=inv))
    if "rijks" in colls:
        for inv in invs[:3]:
            if inv.startswith("SK-"):
                add(S.rijks_by_number(inv), check_acc=False)

    names = it.get("imgs", [])[:4]
    if names:
        infos = S.commons_infos(names)
        for n in names:
            if n in infos:
                add(S.commons_option(n, infos[n]), check_acc=False)

    opts = [o for o in opts if o.get("eff_long")]
    if year is None and not undated_safe:
        ends = [o["date_end"] for o in opts if o.get("date_end")]
        if not ends or min(ends) > MAX_WORK_YEAR:
            out["reason"] = "undated and painter died after 1900"
            out["options"] = opts
            return out
    out["options"] = opts
    good = [o for o in opts if o["eff_long"] >= MIN_LONG]
    if not good:
        out["reason"] = "no lawful image >= %d px" % MIN_LONG if opts else "no lawful image source"
        return out
    out["eligible"] = True
    return out


def main() -> None:
    limit = int(sys.argv[1]) if len(sys.argv) > 1 else 4500
    items = read_json(CACHE / "enriched.json")
    CR = read_json(CACHE / "creators.json")
    path = CACHE / "resolved.json"
    done = read_json(path) if path.exists() else {}
    ranked = sorted(items.values(), key=lambda c: (-(c.get("fame") or c["sl"]), c["qid"]))[:limit]
    todo = [it for it in ranked if it["qid"] not in done]
    print(f"resolving {len(todo)} of {len(ranked)} ranked items ({len(done)} already done)", flush=True)
    S.nga_index()  # load once before threads start
    names = []
    for it in todo:
        ys = [y for y in it.get("inc", []) if isinstance(y, int) and y > 0]
        if ys and min(ys) > MAX_WORK_YEAR:
            continue
        names += it.get("imgs", [])[:4]
    print(f"prefetching Commons file info for {len(names)} files (serial, 40 per request)", flush=True)
    S.commons_infos(names)
    lock = threading.Lock()
    n = 0

    def work(it):
        try:
            return it["qid"], resolve(it, CR)
        except Exception as e:  # keep going; recorded for review
            return it["qid"], {"year": None, "eligible": False, "reason": f"error: {type(e).__name__}: {e}", "options": []}

    with cf.ThreadPoolExecutor(max_workers=6) as ex:
        futs = [ex.submit(work, it) for it in todo]
        for f in cf.as_completed(futs):
            q, r = f.result()
            with lock:
                done[q] = r
                n += 1
                if n % 25 == 0:
                    write_json(path, done, indent=None)
                    ok = sum(1 for v in done.values() if v["eligible"])
                    print(f"  {n}/{len(todo)} resolved, eligible so far {ok}", flush=True)
    write_json(path, done, indent=None)
    ok = sum(1 for v in done.values() if v["eligible"])
    print(f"done: {len(done)} items, {ok} eligible -> cache/resolved.json", flush=True)


if __name__ == "__main__":
    main()
