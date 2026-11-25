#!/usr/bin/env python3
"""Step 9 - movement (流派) and genre (题材) for the selected works, from Wikidata.

For each work: P135 movement and P136 genre on the work itself; when the work
has no movement, the painter's P135 is used and marked `artist`. Labels in
zh-hans (falling back through the other Chinese variants, then English).

Input : manifest.json (artworks[].wikidata, artist wikidata from creators.json)
Output: cache/categories_raw.json   {qid: {movement:[...], genre:[...], movement_from}}
        cache/category_labels.json  {qid: {zh, en}}
The mapping into the app's short category names is done by 10_categories_map.py.
"""
from __future__ import annotations

import json
import sys
import urllib.parse

from common import CACHE, ROOT, get_json, read_json, write_json

ENDPOINT = "https://query.wikidata.org/sparql"
BATCH = 80
ZH = ["zh-hans", "zh-cn", "zh", "zh-sg", "zh-hant", "zh-tw", "zh-hk"]


def sparql(query: str):
    body = urllib.parse.urlencode({"query": query}).encode()
    return get_json(
        ENDPOINT,
        data=body,
        headers={
            "Accept": "application/sparql-results+json",
            "Content-Type": "application/x-www-form-urlencoded",
        },
        timeout=85,
        retries=3,
    )["results"]["bindings"]


def qid(uri: str) -> str:
    return uri.rsplit("/", 1)[1]


def batches(seq, n):
    for i in range(0, len(seq), n):
        yield seq[i : i + n]


def main() -> None:
    manifest = json.loads((ROOT / "manifest.json").read_text())
    works = [a["wikidata"] for a in manifest["artworks"]]

    # Painter of each work (P170), then the works' and painters' P135/P136.
    raw: dict[str, dict] = {q: {"movement": [], "genre": [], "artist": []} for q in works}
    for chunk in batches(works, BATCH):
        vals = " ".join(f"wd:{q}" for q in chunk)
        rows = sparql(f"""SELECT ?item ?p ?v WHERE {{
  VALUES ?item {{ {vals} }}
  VALUES ?p {{ wdt:P135 wdt:P136 wdt:P170 }}
  ?item ?p ?v . FILTER(isIRI(?v))
}}""")
        for r in rows:
            q = qid(r["item"]["value"])
            key = {"P135": "movement", "P136": "genre", "P170": "artist"}[qid(r["p"]["value"])]
            v = qid(r["v"]["value"])
            if v not in raw[q][key]:
                raw[q][key].append(v)

    painters = sorted({a for w in raw.values() for a in w["artist"]})
    painter_mov: dict[str, list[str]] = {}
    for chunk in batches(painters, BATCH):
        vals = " ".join(f"wd:{q}" for q in chunk)
        for r in sparql(f"""SELECT ?e ?v WHERE {{ VALUES ?e {{ {vals} }} ?e wdt:P135 ?v . }}"""):
            painter_mov.setdefault(qid(r["e"]["value"]), []).append(qid(r["v"]["value"]))

    for w in raw.values():
        w["movement_from"] = "work" if w["movement"] else None
        if not w["movement"]:
            for a in w["artist"]:
                for m in painter_mov.get(a, []):
                    if m not in w["movement"]:
                        w["movement"].append(m)
            if w["movement"]:
                w["movement_from"] = "artist"

    ids = sorted({v for w in raw.values() for k in ("movement", "genre") for v in w[k]})
    labels: dict[str, dict] = {}
    langs = ", ".join(f'"{l}"' for l in ZH + ["en"])
    for chunk in batches(ids, BATCH):
        vals = " ".join(f"wd:{q}" for q in chunk)
        got: dict[str, dict[str, str]] = {}
        for r in sparql(f"""SELECT ?e ?l WHERE {{ VALUES ?e {{ {vals} }}
  ?e rdfs:label ?l . FILTER(LANG(?l) IN ({langs})) }}"""):
            got.setdefault(qid(r["e"]["value"]), {})[r["l"]["xml:lang"]] = r["l"]["value"]
        for q in chunk:
            g = got.get(q, {})
            labels[q] = {"zh": next((g[l] for l in ZH if l in g), None), "en": g.get("en")}

    write_json(CACHE / "categories_raw.json", raw)
    write_json(CACHE / "category_labels.json", labels)
    n_mov = sum(1 for w in raw.values() if w["movement"])
    n_gen = sum(1 for w in raw.values() if w["genre"])
    print(f"works {len(raw)}  with movement {n_mov} (from artist {sum(1 for w in raw.values() if w['movement_from'] == 'artist')})  with genre {n_gen}  labels {len(labels)}", file=sys.stderr)


if __name__ == "__main__":
    main()
