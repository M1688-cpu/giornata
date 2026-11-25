#!/usr/bin/env python3
"""Step 10 - build the Giornata content packs (format giornata-pack/1).

Two packs share one `collection.json`:
  masterpieces-500-std.tar   collection.json + thumb/<slug>.jpg + read/<slug>.jpg
  masterpieces-500-hd.tar    collection.json + original/<slug>.jpg
plus `catalog.json`, the small file the app reads first (pack list, sizes,
SHA-256 of every file it will download).

Tar: plain POSIX ustar, no compression (JPEG does not compress), ASCII names
only, regular files only; collection.json is the first entry so the app can
check it before reading images. Every image's SHA-256 is in collection.json.

Categories (guide §5 "流派等不在源数据中的标签，记为人工编辑字段"):
  movement     Wikidata P135 on the work, else on the painter (source noted),
               grouped into 17 periods;
  genre        Wikidata P136, grouped into 10 subjects;
               works Wikidata leaves empty get an editorial value from
               editorial_categories.json (source "editorial");
  composition  labelled by eye from composition_labels.txt (KU-PCP's nine
               classes), status "draft".

Inputs : manifest.json, cache/categories_raw.json, composition_labels.txt,
         editorial_categories.json,
         cache/pack/{thumb,read}/<slug>.jpg + cache/pack/derive.out (tools/imgtool derive)
Output : dist/  (git-ignored)
Usage  : python3 -I tools/10_pack.py [version]   (default version 1)
"""
from __future__ import annotations

import hashlib
import io
import json
import pathlib
import re
import sys
import tarfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
CACHE = ROOT / "cache"
DIST = ROOT / "dist"
PACK_ID = "masterpieces-500"
TITLE = "名画 500 幅"

# Wikidata movement QID -> period. Order of PERIODS is the display order.
PERIODS = [
    ("gothic", "哥特与早期文艺复兴"),
    ("northern", "北方文艺复兴"),
    ("renaissance", "文艺复兴盛期"),
    ("venetian", "威尼斯画派"),
    ("mannerism", "风格主义"),
    ("baroque", "巴洛克"),
    ("dutch", "荷兰黄金时代"),
    ("rococo", "洛可可"),
    ("neoclassicism", "新古典主义"),
    ("romanticism", "浪漫主义"),
    ("academic", "学院派"),
    ("realism", "现实主义"),
    ("symbolism", "象征主义与前拉斐尔派"),
    ("impressionism", "印象派"),
    ("postimpressionism", "后印象派"),
    ("modern", "表现主义与现代"),
    ("ukiyoe", "浮世绘"),
]
MOVEMENT = {
    "gothic": "Q979160 Q1472236 Q913340 Q46825 Q1332178",
    "northern": "Q443153 Q610877 Q2455000 Q2632089 Q3818926",
    "renaissance": "Q1474884 Q1404472 Q4692 Q2914470 Q430167 Q15885248 Q3578035 Q1407578",
    "venetian": "Q610687 Q3578530",
    "mannerism": "Q131808",
    "baroque": "Q37853 Q6076361 Q1994273 Q808561 Q6076358 Q62506 Q3624106 Q170292",
    "dutch": "Q2352880",
    "rococo": "Q122960 Q5668507 Q1185399",
    "neoclassicism": "Q14378 Q577147 Q19953536 Q16191884 Q54111",
    "romanticism": "Q37068 Q2477112 Q3088366 Q3374359 Q2614483 Q943853 Q680559",
    "academic": "Q189458 Q42865 Q765606 Q189772 Q17006264",
    "realism": "Q2642826 Q10857409 Q143357 Q109260 Q55996 Q837024 Q180902 Q55995",
    "symbolism": "Q164800 Q184814 Q256922 Q34636 Q1294605 Q2405999 Q463283 Q1786363",
    "impressionism": "Q40415",
    "postimpressionism": "Q166713 Q150091 Q200034 Q2487023 Q382056 Q847847 Q889525 Q503708 Q848365 Q281108 Q751880",
    "modern": "Q80113 Q166593 Q3408836 Q128115 Q38166 Q878985",
    "ukiyoe": "Q185905",
}
GENRES = [
    ("religious", "宗教", "Q2864737"),
    ("mythology", "神话", "Q3374376"),
    ("history", "历史", "Q742333 Q3374353 Q131199326"),
    ("portrait", "肖像", "Q134307 Q192110 Q1551015 Q3399515 Q19547247 Q19968941 Q1433099 Q30303254 Q1400853 Q2415378"),
    ("genre", "风俗", "Q1047337 Q1185399 Q15023124 Q128758 Q18811686 Q185905 Q5448026 Q29527347"),
    ("landscape", "风景", "Q191163 Q1935974 Q166030 Q158607 Q138006427 Q141399995 Q2278308"),
    ("stilllife", "静物", "Q170571 Q12303833 Q2457203 Q733095 Q56199405"),
    ("nude", "裸体", "Q40446 Q3064465"),
    ("allegory", "寓意", "Q2839016"),
    ("animal", "动物", "Q16875712"),
]
COMPOSITION = [
    ("c", "center", "中心"),
    ("t", "thirds", "三分法"),
    ("s", "symmetric", "对称"),
    ("d", "diagonal", "对角线"),
    ("a", "triangle", "三角形"),
    ("h", "horizontal", "水平"),
    ("v", "vertical", "垂直"),
    ("r", "curved", "曲线"),
    ("p", "pattern", "重复图案"),
]


def sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def slug(artwork_id: str) -> str:
    """File name stem for an artwork ID: `met:436105` -> `met_436105`."""
    return re.sub(r"[^A-Za-z0-9_.-]", "-", artwork_id.replace(":", "_"))


def lookup(table: dict[str, str]) -> dict[str, str]:
    return {q: key for key, qs in table.items() for q in qs.split()}


def main() -> None:
    version = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    manifest = json.loads((ROOT / "manifest.json").read_text())
    raw = json.loads((CACHE / "categories_raw.json").read_text())
    comp_lines = [
        l.split() for l in (ROOT / "composition_labels.txt").read_text().splitlines()
        if l.strip() and not l.startswith("#")
    ]
    comp_by_index = {int(i): codes.split(",") for i, codes in comp_lines}
    comp_code = {c: key for c, key, _ in COMPOSITION}
    mov_of = lookup(MOVEMENT)
    gen_of = lookup({k: qs for k, _, qs in GENRES})
    editorial = json.loads((ROOT / "editorial_categories.json").read_text())
    derived = {}
    for line in (CACHE / "pack" / "derive.out").read_text().splitlines():
        src, w, h, rw, rh, tw, th = line.split("\t")
        derived[src] = dict(w=int(w), h=int(h), rw=int(rw), rh=int(rh), tw=int(tw), th=int(th))
    assets = {a["artwork_id"]: a for a in manifest["assets"]}

    unmapped: set[str] = set()
    artworks = []
    for i, art in enumerate(manifest["artworks"], start=1):
        q = art["wikidata"]
        stem = slug(art["id"])
        asset = assets[art["id"]]
        d = derived[asset["path"]]
        cat = raw[q]
        movement = []
        for m in cat["movement"]:
            k = mov_of.get(m)
            if k and k not in movement:
                movement.append(k)
            elif not k:
                unmapped.add(m)
        movement.sort(key=[p for p, _ in PERIODS].index)
        genre = []
        for g in cat["genre"]:
            k = gen_of.get(g)
            if k and k not in genre:
                genre.append(k)
        ed = editorial.get(art["id"], {})
        mov_src = f"wikidata:P135 ({'work' if cat['movement_from'] == 'work' else 'painter'})" if movement else None
        gen_src = "wikidata:P136" if genre else None
        if not movement and ed.get("movement"):
            movement, mov_src = ed["movement"], "editorial"
        if not genre and ed.get("genre"):
            genre, gen_src = ed["genre"], "editorial"
        files = {}
        for variant, w, h in (("thumb", d["tw"], d["th"]), ("read", d["rw"], d["rh"])):
            p = CACHE / "pack" / variant / f"{stem}.jpg"
            files[variant] = {"path": f"{variant}/{stem}.jpg", "width": w, "height": h,
                              "bytes": p.stat().st_size, "sha256": sha256(p)}
        files["original"] = {"path": f"original/{stem}.jpg", "width": d["w"], "height": d["h"],
                             "bytes": asset["bytes"], "sha256": asset["sha256"]}
        artworks.append({
            "id": art["id"],
            "title_zh": art["title_zh"],
            "title_en": art["title_en"],
            "artist_zh": art["artist_zh"],
            "artist_en": art["artist_en"],
            "artist_life": art["artist_life"],
            "year": art["year"],
            "date_display": art["date_display"] or (str(art["year"]) if art["year"] else None),
            "collection": art["collection"],
            "accession": art["accession"],
            "name_status": art["name_status"],
            "categories": {
                "movement": movement,
                "genre": genre,
                "composition": [comp_code[c] for c in comp_by_index[i]],
            },
            "category_sources": {
                "movement": mov_src,
                "genre": gen_src,
                "composition": "editorial (draft, labelled by eye)",
            },
            "source_institution": asset["source_institution"],
            "source_record": asset["source_record"],
            "license": asset["license"],
            "files": files,
        })

    collection = {
        "format": "giornata-pack/1",
        "pack": PACK_ID,
        "title": TITLE,
        "version": version,
        "generated": manifest["generated"],
        "rights_policy": manifest["rights_policy"],
        "vocabulary": {
            "movement": [{"key": k, "zh": zh} for k, zh in PERIODS],
            "genre": [{"key": k, "zh": zh} for k, zh, _ in GENRES],
            "composition": [{"key": key, "zh": zh} for _, key, zh in COMPOSITION],
        },
        "artworks": artworks,
    }

    DIST.mkdir(exist_ok=True)
    coll_bytes = json.dumps(collection, ensure_ascii=False, indent=1).encode()
    (DIST / "collection.json").write_bytes(coll_bytes)

    def build(name: str, variants: list[str], source) -> pathlib.Path:
        out = DIST / name
        with tarfile.open(out, "w", format=tarfile.USTAR_FORMAT) as tar:
            info = tarfile.TarInfo("collection.json")
            info.size = len(coll_bytes)
            info.mtime = 0
            tar.addfile(info, io.BytesIO(coll_bytes))
            for a in artworks:
                for v in variants:
                    f = a["files"][v]
                    p = source(a, v)
                    assert p.stat().st_size == f["bytes"], p
                    info = tar.gettarinfo(str(p), arcname=f["path"])
                    info.uid = info.gid = 0
                    info.uname = info.gname = ""
                    info.mtime = 0
                    with p.open("rb") as fh:
                        tar.addfile(info, fh)
        return out

    std = build(f"{PACK_ID}-std.tar", ["thumb", "read"],
                lambda a, v: CACHE / "pack" / v / f"{slug(a['id'])}.jpg")
    hd = build(f"{PACK_ID}-hd.tar", ["original"],
               lambda a, v: ROOT / assets[a["id"]]["path"])

    def entry(path: pathlib.Path, kind: str, title: str, note: str) -> dict:
        return {"file": path.name, "kind": kind, "title": title, "note": note,
                "bytes": path.stat().st_size, "sha256": sha256(path)}

    catalog = {
        "format": "giornata-catalog/1",
        "packs": [{
            "id": PACK_ID,
            "title": TITLE,
            "version": version,
            "artworks": len(artworks),
            "collection": {"file": "collection.json", "bytes": len(coll_bytes),
                           "sha256": hashlib.sha256(coll_bytes).hexdigest()},
            "variants": [
                entry(std, "standard", "标准版", "缩略图与阅读图（长边 2400 px）"),
                entry(hd, "hd", "高清原图", "原图，最长边 3000–8192 px"),
            ],
        }],
    }
    (DIST / "catalog.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=1))

    n = len(artworks)
    no_mov = sum(1 for a in artworks if not a["categories"]["movement"])
    no_gen = sum(1 for a in artworks if not a["categories"]["genre"])
    print(f"{n} works · no movement {no_mov} · no genre {no_gen} · unmapped movement QIDs {sorted(unmapped)}")
    for key in ("movement", "genre", "composition"):
        counts = {}
        for a in artworks:
            for v in a["categories"][key]:
                counts[v] = counts.get(v, 0) + 1
        print(f"  {key}: {counts}")
    for v in catalog["packs"][0]["variants"]:
        print(f"{v['file']}: {v['bytes'] / 1e6:.1f} MB")
    assert hd.stat().st_size < 2_000_000_000, "HD pack must stay under GitHub's 2 GiB asset limit"


if __name__ == "__main__":
    main()
