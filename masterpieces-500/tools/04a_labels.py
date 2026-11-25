#!/usr/bin/env python3
"""Step 4a - refresh labels and Wikipedia titles through the Wikidata API.

The SPARQL label pass can miss labels, and Wikidata labels can be vandalised
(one painting's English label was junk text). For every eligible painting and
its painter this fetches labels (en, zh variants) and the English / Chinese
Wikipedia sitelink titles, which are far harder to vandalise, and stores them
as `labels` (refreshed), `enwiki`, `zhwiki`.

Input : cache/resolved.json, cache/enriched.json, cache/creators.json
Output: the same two files, updated in place
"""
from __future__ import annotations

import urllib.parse

from common import CACHE, get_json, read_json, write_json

LANGS = "en|zh-hans|zh-cn|zh-sg|zh|zh-hant|zh-tw|zh-hk"
API = "https://www.wikidata.org/w/api.php"


def fetch(ids: list[str]) -> dict:
    out = {}
    for i in range(0, len(ids), 50):
        part = ids[i : i + 50]
        url = API + "?" + urllib.parse.urlencode({
            "action": "wbgetentities", "format": "json", "ids": "|".join(part),
            "props": "labels|sitelinks", "languages": LANGS, "sitefilter": "enwiki|zhwiki",
        })
        out.update(get_json(url, timeout=60).get("entities", {}))
    return out


def merge(store: dict, entities: dict) -> int:
    n = 0
    for q, e in entities.items():
        if q not in store or "labels" not in e:
            continue
        rec = store[q]
        for lang, v in e.get("labels", {}).items():
            if rec["labels"].get(lang) != v["value"]:
                rec["labels"][lang] = v["value"]
        sl = e.get("sitelinks", {})
        rec["enwiki"] = sl.get("enwiki", {}).get("title")
        rec["zhwiki"] = sl.get("zhwiki", {}).get("title")
        n += 1
    return n


def main() -> None:
    resolved = read_json(CACHE / "resolved.json")
    items = read_json(CACHE / "enriched.json")
    creators = read_json(CACHE / "creators.json")
    elig = [q for q, r in resolved.items() if r["eligible"] and q in items]
    cids = sorted({c for q in elig for c in items[q]["creators"]})
    print(f"refreshing {len(elig)} paintings and {len(cids)} painters", flush=True)
    print("  paintings:", merge(items, fetch(elig)), flush=True)
    print("  painters:", merge(creators, fetch(cids)), flush=True)
    write_json(CACHE / "enriched.json", items, indent=None)
    write_json(CACHE / "creators.json", creators, indent=None)
    miss_en = [c for c in cids if not creators[c]["labels"].get("en")]
    print(f"painters still without an English label: {len(miss_en)} {miss_en[:5]}", flush=True)


if __name__ == "__main__":
    main()
