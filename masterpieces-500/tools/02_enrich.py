#!/usr/bin/env python3
"""Step 2 - enrich the top of the fame ranking with details from Wikidata.

For the TOP_N paintings by sitelinks: image file(s), inception year, holding
collection(s), inventory numbers, museum object IDs, size, labels (en / zh).
Also labels, life dates and countries for their creators.

Input : cache/candidates.json
Output: cache/enriched.json  (items)   cache/creators.json  (creators)
"""
from __future__ import annotations

import sys
import urllib.parse

from common import CACHE, get_json, read_json, write_json

ENDPOINT = "https://query.wikidata.org/sparql"
TOP_N = 4500
BATCH = 80

PROPS = {
    "P18": "imgs",
    "P571": "inc",
    "P195": "colls",
    "P217": "invs",
    "P2048": "h",
    "P2049": "w",
    "P3634": "met",
    "P4610": "aic",
    "P11110": "cma",
    "P4683": "nga",
    "P2539": "nm",
    "P9121": "nmo",
    "P5823": "bel",
    "P1476": "title",
}
LANGS = ["en", "zh-hans", "zh-cn", "zh", "zh-sg", "zh-hant", "zh-tw", "zh-hk", "de", "fr", "nl", "es", "it", "ru"]


def sparql(query: str, timeout: float = 85):
    body = urllib.parse.urlencode({"query": query}).encode()
    return get_json(
        ENDPOINT,
        data=body,
        headers={
            "Accept": "application/sparql-results+json",
            "Content-Type": "application/x-www-form-urlencoded",
        },
        timeout=timeout,
        retries=3,
    )["results"]["bindings"]


def qid(uri: str) -> str:
    return uri.rsplit("/", 1)[1]


def year_of(lit: str):
    neg = lit.startswith("-")
    s = lit.lstrip("+-")
    try:
        y = int(s[:4])
    except ValueError:
        return None
    return -y if neg else y


def props_query(items: list[str]) -> str:
    vals = " ".join(f"wd:{q}" for q in items)
    ps = " ".join(f"wdt:{p}" for p in PROPS)
    return f"""SELECT ?item ?p ?v WHERE {{
  VALUES ?item {{ {vals} }}
  VALUES ?p {{ {ps} }}
  ?item ?p ?v .
}}"""


def labels_query(ids: list[str]) -> str:
    vals = " ".join(f"wd:{q}" for q in ids)
    langs = ", ".join(f'"{l}"' for l in LANGS)
    return f"""SELECT ?e ?l WHERE {{
  VALUES ?e {{ {vals} }}
  ?e rdfs:label ?l . FILTER(LANG(?l) IN ({langs}))
}}"""


def creators_query(ids: list[str]) -> str:
    vals = " ".join(f"wd:{q}" for q in ids)
    return f"""SELECT ?e ?born ?died ?country WHERE {{
  VALUES ?e {{ {vals} }}
  OPTIONAL {{ ?e wdt:P569 ?born }}
  OPTIONAL {{ ?e wdt:P570 ?died }}
  OPTIONAL {{ ?e wdt:P27 ?country }}
}}"""


def batches(seq, n):
    for i in range(0, len(seq), n):
        yield seq[i : i + n]


def fame(c: dict) -> int:
    return c.get("fame") or c["sl"]


def main() -> None:
    cands = read_json(CACHE / "candidates.json")
    ranked = sorted(cands.values(), key=lambda c: (-fame(c), c["qid"]))[:TOP_N]
    target = {c["qid"] for c in ranked} | {q for q, c in cands.items() if "series" in c}
    path = CACHE / "enriched.json"
    items: dict[str, dict] = read_json(path) if path.exists() else {}
    missing = [q for q in sorted(target, key=lambda q: (-fame(cands[q]), q)) if q not in items]
    print(f"target {len(target)} items; already enriched {len(items)}; to enrich {len(missing)}", flush=True)
    for q in missing:
        c = items[q] = dict(cands[q])
        for k in PROPS.values():
            c[k] = []
        c["labels"] = {}

    for n, chunk in enumerate(batches(missing, BATCH), 1):
        for r in sparql(props_query(chunk)):
            q = qid(r["item"]["value"])
            prop = r["p"]["value"].rsplit("/", 1)[1]
            key = PROPS[prop]
            v = r["v"]
            val = v["value"]
            if prop == "P18":
                val = urllib.parse.unquote(val.rsplit("/", 1)[1])
            elif prop == "P571":
                val = year_of(val)
            elif prop == "P195":
                val = qid(val)
            elif prop == "P1476":
                val = {"lang": v.get("xml:lang"), "text": val}
            elif prop in ("P2048", "P2049"):
                try:
                    val = float(val)
                except ValueError:
                    continue
            if val is None:
                continue
            if val not in items[q][key]:
                items[q][key].append(val)
        for r in sparql(labels_query(chunk)):
            q = qid(r["e"]["value"])
            items[q]["labels"][r["l"]["xml:lang"]] = r["l"]["value"]
        print(f"  items {min(n * BATCH, len(missing))}/{len(missing)}", flush=True)
    # carry the latest series / fame tags into every enriched record
    for q, c in items.items():
        if q in cands:
            for k in ("series", "fame"):
                if k in cands[q]:
                    c[k] = cands[q][k]
    write_json(path, items, indent=None)

    cpath = CACHE / "creators.json"
    creators: dict[str, dict] = read_json(cpath) if cpath.exists() else {}
    creator_ids = sorted({cr for c in items.values() for cr in c["creators"]} - set(creators))
    for q in creator_ids:
        creators[q] = {"qid": q, "labels": {}, "born": None, "died": None, "countries": []}
    for chunk in batches(creator_ids, 100):
        for r in sparql(labels_query(chunk)):
            creators[qid(r["e"]["value"])]["labels"][r["l"]["xml:lang"]] = r["l"]["value"]
        for r in sparql(creators_query(chunk)):
            c = creators[qid(r["e"]["value"])]
            if "born" in r and c["born"] is None:
                c["born"] = year_of(r["born"]["value"])
            if "died" in r and c["died"] is None:
                c["died"] = year_of(r["died"]["value"])
            if "country" in r:
                cc = qid(r["country"]["value"])
                if cc not in c["countries"]:
                    c["countries"].append(cc)
    write_json(cpath, creators, indent=None)
    print(f"enriched {len(items)} items, {len(creators)} creators (+{len(creator_ids)} new)", flush=True)


if __name__ == "__main__":
    main()
