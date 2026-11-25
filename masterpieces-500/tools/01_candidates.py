#!/usr/bin/env python3
"""Step 1 - candidate paintings from Wikidata (light query).

Fame proxy: number of sitelinks of the painting item (Wikipedia language
editions etc.). Only (item, creator, sitelinks, type) is fetched here; the
heavy fields come in step 2 for the top of the ranking.

Rights pre-filter (conservative, see README): the painter died in or before
MAX_DEATH_YEAR, so life + 70 has expired everywhere that matters. The work's
own date (<= 1930, US public domain) is checked in step 2.

Output: cache/painters.json, cache/candidates.json
"""
from __future__ import annotations

import sys
import urllib.parse

from common import CACHE, get_json, read_json, write_json

ENDPOINT = "https://query.wikidata.org/sparql"
MIN_PAINTER_SL = 25
MAX_DEATH_YEAR = 1955
MIN_PAINTING_SL = 6
CHUNK = 12

# P31 values that denote a single painted work (a plain painting plus the
# common specialised kinds). Series / groups / drawings / prints are excluded.
TYPES = {
    "Q3305213": "painting",
    "Q22669139": "fresco",
    "Q15711026": "altarpiece",
    "Q79218": "triptych",
    "Q848330": "tondo",
    "Q1278452": "polyptych",
    "Q3513449": "devotional panel",
    "Q475476": "diptych",
    "Q18761202": "watercolor painting",
    "Q219423": "mural",
    "Q11801536": "winged altarpiece",
}

PAINTERS_Q = f"""
SELECT ?p ?sl ?dod WHERE {{
  ?p wdt:P106 wd:Q1028181 ; wikibase:sitelinks ?sl ; wdt:P570 ?dod .
  FILTER(?sl >= {MIN_PAINTER_SL})
  FILTER(YEAR(?dod) <= {MAX_DEATH_YEAR})
}}
"""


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


def painters() -> dict:
    path = CACHE / "painters.json"
    if path.exists():
        return read_json(path)
    out = {}
    for r in sparql(PAINTERS_Q):
        dod = r["dod"]["value"]
        year = -int(dod[1:5]) if dod.startswith("-") else int(dod[:4])
        out[qid(r["p"]["value"])] = {"sl": int(r["sl"]["value"]), "died": year}
    write_json(path, out)
    return out


def chunk_query(qids: list[str]) -> str:
    creators = " ".join(f"wd:{q}" for q in qids)
    types = " ".join(f"wd:{t}" for t in TYPES)
    return f"""SELECT ?item ?creator ?sl ?type WHERE {{
  VALUES ?creator {{ {creators} }}
  VALUES ?type {{ {types} }}
  ?item wdt:P170 ?creator ; wikibase:sitelinks ?sl ; wdt:P31 ?type .
  FILTER(?sl >= {MIN_PAINTING_SL})
}}"""


def run_chunk(qids: list[str]) -> list[dict]:
    try:
        return sparql(chunk_query(qids))
    except Exception as e:  # timeout etc.: split and retry
        if len(qids) == 1:
            print(f"  ! giving up on {qids[0]}: {e}", file=sys.stderr, flush=True)
            return []
        mid = len(qids) // 2
        print(f"  split {len(qids)} -> {mid}+{len(qids) - mid} ({type(e).__name__})", file=sys.stderr, flush=True)
        return run_chunk(qids[:mid]) + run_chunk(qids[mid:])


def main() -> None:
    ps = painters()
    print(f"painters (sitelinks>={MIN_PAINTER_SL}, died<={MAX_DEATH_YEAR}): {len(ps)}", flush=True)
    order = sorted(ps, key=lambda q: -ps[q]["sl"])
    cands: dict[str, dict] = {}
    n_chunks = (len(order) + CHUNK - 1) // CHUNK
    for i in range(0, len(order), CHUNK):
        for r in run_chunk(order[i : i + CHUNK]):
            q = qid(r["item"]["value"])
            c = cands.setdefault(
                q, {"qid": q, "creators": [], "sl": int(r["sl"]["value"]), "types": []}
            )
            cr = qid(r["creator"]["value"])
            if cr not in c["creators"]:
                c["creators"].append(cr)
            t = qid(r["type"]["value"])
            if t not in c["types"]:
                c["types"].append(t)
        print(f"  chunk {i // CHUNK + 1}/{n_chunks}: items so far {len(cands)}", flush=True)
    write_json(CACHE / "candidates.json", cands, indent=None)
    print(f"candidates: {len(cands)} -> cache/candidates.json", flush=True)


if __name__ == "__main__":
    main()
