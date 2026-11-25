#!/usr/bin/env python3
"""Step 4b - Chinese display names, era folders and unique file names.

Giornata's importer uses the file name (without extension) as the artwork
title and reads no sidecar data, so the name carries the information:

    <artist>《<title>》.jpg            e.g.  克劳德·莫奈《印象·日出》.jpg

Chinese names come from Wikidata labels (zh-hans > zh-cn > zh-sg > zh >
zh-hant ...; traditional forms are converted with the system ICU transform).
tools/zh_overrides.json (qid -> {title_zh, artist_zh}) wins over Wikidata and
fills the gaps; those entries are drafts written for this project.

Input : cache/selection.json, cache/enriched.json, cache/creators.json
Output: cache/names.json   cache/names_todo.json (works still lacking a zh name)
"""
from __future__ import annotations

import collections
import json
import pathlib
import re
import subprocess
import unicodedata

from common import CACHE, ROOT, read_json, write_json

HERE = pathlib.Path(__file__).resolve().parent
HANS = ["zh-hans", "zh-cn", "zh-sg"]
OTHER_ZH = ["zh", "zh-hant", "zh-tw", "zh-hk"]


def to_hans(strings: list[str]) -> list[str]:
    out: list[str] = []
    for i in range(0, len(strings), 150):
        part = strings[i : i + 150]
        r = subprocess.run(
            ["osascript", "-l", "JavaScript", str(HERE / "hans.js"), *part],
            capture_output=True, text=True, timeout=120,
        )
        if r.returncode != 0:
            raise RuntimeError(r.stderr)
        out += json.loads(r.stdout)
    return out


HAS_CJK = re.compile(r"[㐀-鿿]")


def clean_wiki(t):
    """Wikipedia title without a trailing disambiguation bracket."""
    return re.sub(r"\s*[（(].*?[）)]\s*$", "", t).strip() if t else None


def pick_en(label, wiki_title):
    """English display name; the Wikipedia title replaces a label that looks vandalised."""
    w = clean_wiki(wiki_title)
    if label and w and len(label) > len(w) + 25:
        return w
    return label or w



def zh_label(labels: dict) -> tuple[str | None, str | None]:
    """(label in Simplified Chinese, source language) or (None, None)."""
    for lang in HANS:
        if labels.get(lang) and HAS_CJK.search(labels[lang]):
            return labels[lang], lang
    for lang in OTHER_ZH:
        if labels.get(lang) and HAS_CJK.search(labels[lang]):
            return labels[lang], lang + "->hans"
    return None, None


def safe(s: str) -> str:
    s = "".join(ch for ch in s if unicodedata.category(ch) not in ("Cc", "Cf"))
    s = s.replace("/", "／").replace(":", "：").replace("\\", "＼")
    s = re.sub(r"\s+", " ", s).strip().strip(".")
    return s


def bucket_for(year, died):
    y = year
    if y is None:
        return "00 年代待核"
    if y <= 1399:
        return "01 1399以前"
    for lo, hi, n in [(1400, 1499, "02"), (1500, 1599, "03"), (1600, 1699, "04"), (1700, 1799, "05"),
                      (1800, 1849, "06"), (1850, 1879, "07"), (1880, 1899, "08"), (1900, 1929, "09")]:
        if lo <= y <= hi:
            return f"{n} {lo}-{hi}"
    return "09 1900-1929"


def main() -> None:
    sel = read_json(CACHE / "selection.json")
    items = read_json(CACHE / "enriched.json")
    CR = read_json(CACHE / "creators.json")
    ov_path = HERE / "zh_overrides.json"
    ov = read_json(ov_path) if ov_path.exists() else {}

    # --- gather zh strings and convert the traditional ones in one batch
    pending: list[tuple[str, str, str]] = []  # (kind, id, text)
    rec: dict[str, dict] = {}
    for e in sel:
        q = e["qid"]
        it = items[q]
        cq = e["creator"]
        t_zh, t_src = zh_label(it.get("labels", {}))
        a_zh, a_src = zh_label(CR.get(cq, {}).get("labels", {}))
        rec[q] = {
            "title_en": pick_en(it.get("labels", {}).get("en"), it.get("enwiki")),
            "artist_en": pick_en(CR.get(cq, {}).get("labels", {}).get("en"), CR.get(cq, {}).get("enwiki")),
            "zhwiki": clean_wiki(it.get("zhwiki")),
            "title_zh": t_zh, "title_zh_src": f"wikidata:{t_src}" if t_src else None,
            "artist_zh": a_zh, "artist_zh_src": f"wikidata:{a_src}" if a_src else None,
        }
        if t_zh:
            pending.append(("title", q, clean_wiki(t_zh)))
        if a_zh:
            pending.append(("artist", cq, clean_wiki(a_zh)))
    for e in sel:
        zw = rec[e["qid"]].get("zhwiki")
        if zw:
            pending.append(("zhwiki", e["qid"], zw))
    conv = to_hans([p[2] for p in pending])
    artist_conv: dict[str, str] = {}
    for (kind, ident, _), s in zip(pending, conv):
        if kind == "title":
            rec[ident]["title_zh"] = s
        elif kind == "zhwiki":
            rec[ident]["zhwiki"] = s
        else:
            artist_conv[ident] = s
    for e in sel:
        q, cq = e["qid"], e["creator"]
        if cq in artist_conv:
            rec[q]["artist_zh"] = artist_conv[cq]

    flagged = [(q, r["title_zh"], r["zhwiki"]) for q, r in rec.items()
               if r["title_zh"] and r.get("zhwiki") and r["zhwiki"] != r["title_zh"]]
    write_json(CACHE / "names_zh_check.json", [{"qid": q, "label": a, "zhwiki": b} for q, a, b in flagged])
    print(f"zh label differs from the zh.wikipedia title for {len(flagged)} works -> cache/names_zh_check.json")

    # --- overrides
    for q, r in rec.items():
        o = ov.get(q, {})
        if o.get("title_zh"):
            r["title_zh"], r["title_zh_src"] = o["title_zh"], "draft-override"
        if o.get("artist_zh"):
            r["artist_zh"], r["artist_zh_src"] = o["artist_zh"], "draft-override"
    # Mainland-convention fixes for painter names (applied to whatever Wikidata gave)
    fix = ov.get("_artist_fix", {})
    for r in rec.values():
        if r["artist_zh"] in fix:
            r["artist_zh"], r["artist_zh_src"] = fix[r["artist_zh"]], "draft-override"
    # artist overrides keyed by creator qid ("A:Q5582") apply to every work of that painter
    for e in sel:
        o = ov.get("A:" + e["creator"], {})
        if o.get("artist_zh"):
            rec[e["qid"]]["artist_zh"], rec[e["qid"]]["artist_zh_src"] = o["artist_zh"], "draft-override"

    # --- stems and unique names
    stems: dict[str, str] = {}
    for e in sel:
        q = e["qid"]
        r = rec[q]
        t = r["title_zh"] or r["title_en"] or q
        a = r["artist_zh"] or r["artist_en"] or ""
        t = t.replace("《", "").replace("》", "")
        t = t if len(t) <= 48 else t[:47] + "…"
        stem = safe(f"{a}《{t}》" if a else f"《{t}》")
        stems[q] = stem
    count = collections.Counter(stems.values())
    seen: collections.Counter = collections.Counter()
    for e in sel:
        q = e["qid"]
        stem = stems[q]
        if count[stem] > 1:
            y = e["year"]
            suffix = f"（{y}）" if y else f"（{e['option']['inst']}）"
            stem = stem + suffix
            stems[q] = stem
    count2 = collections.Counter(stems.values())
    for e in sel:
        q = e["qid"]
        if count2[stems[q]] > 1:
            seen[stems[q]] += 1
            if seen[stems[q]] > 1:
                stems[q] = f"{stems[q]}（{seen[stems[q]]}）"

    out = {}
    todo = []
    for e in sel:
        q = e["qid"]
        r = rec[q]
        cq = e["creator"]
        out[q] = {
            **r,
            "bucket": bucket_for(e["year"], CR.get(cq, {}).get("died")),
            "stem": stems[q],
        }
        miss = []
        if not r["title_zh"]:
            miss.append("title")
        if not r["artist_zh"]:
            miss.append("artist")
        if miss:
            todo.append({"qid": q, "creator": cq, "missing": miss, "title_en": r["title_en"],
                         "artist_en": r["artist_en"], "title_zh": r["title_zh"], "artist_zh": r["artist_zh"],
                         "year": e["year"]})
    write_json(CACHE / "names.json", out, indent=None)
    write_json(CACHE / "names_todo.json", todo)
    n_t = sum(1 for t in todo if "title" in t["missing"])
    n_a = len({t["creator"] for t in todo if "artist" in t["missing"]})
    print(f"names for {len(out)} works; missing zh title: {n_t}; artists without zh name: {n_a}")
    print(f"longest stem: {max(len(v['stem']) for v in out.values())} chars; todo -> cache/names_todo.json")


if __name__ == "__main__":
    main()
