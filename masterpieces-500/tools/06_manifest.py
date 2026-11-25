#!/usr/bin/env python3
"""Step 6 - manifest.json, manifest.csv and SOURCES.md.

Field names follow the development guide section 7 (artworks / assets). The
importer does not read these files; they are for provenance, the licence
record and a later content-pack importer.

Input : cache/selection.json names.json downloads.json enriched.json creators.json
Output: manifest.json  manifest.csv  SOURCES.md
"""
from __future__ import annotations

import collections
import csv
import datetime
import urllib.parse

from common import CACHE, ROOT, get_json, read_json, write_json
import sources as S

FORMAT = "giornata-collection/1"


def life(c):
    if not c:
        return None
    b, d = c.get("born"), c.get("died")
    if b is None and d is None:
        return None
    return f"{b if b is not None else '?'}–{d if d is not None else '?'}"


def collection_labels(qids: list[str]) -> dict[str, dict]:
    out: dict[str, dict] = {}
    for i in range(0, len(qids), 50):
        part = qids[i : i + 50]
        url = ("https://www.wikidata.org/w/api.php?action=wbgetentities&format=json&props=labels"
               "&languages=en|zh-hans|zh-cn|zh&ids=" + "|".join(part))
        for q, e in get_json(url).get("entities", {}).items():
            L = e.get("labels", {})
            out[q] = {"en": L.get("en", {}).get("value"),
                      "zh": next((L[k]["value"] for k in ("zh-hans", "zh-cn", "zh") if k in L), None)}
    return out


def main() -> None:
    sel = read_json(CACHE / "selection.json")
    names = read_json(CACHE / "names.json")
    dl = read_json(CACHE / "downloads.json")
    items = read_json(CACHE / "enriched.json")
    CR = read_json(CACHE / "creators.json")
    sel = [e for e in sel if e["qid"] in dl]  # only works that were actually fetched

    coll_ids = sorted({c for e in sel for c in items[e["qid"]].get("colls", [])})
    CL = collection_labels(coll_ids)

    artworks, assets, rows = [], [], []
    for e in sel:
        q = e["qid"]
        nm = names[q]
        d = dl[q]
        o = {**e["option"], **d.get("option", {})}  # the option that was actually used
        if d.get("fallback"):  # a different record than the one selected: drop its descriptive fields
            for k in ("title", "artist", "date", "date_end", "medium", "dimensions", "credit", "accession"):
                o[k] = None
        it = items[q]
        cr = CR.get(e["creator"], {})
        inst = o["inst"]
        aid = f"{inst}:{o['source_id']}" if inst != "commons" else f"wd:{q}"
        colls = [CL[c]["en"] for c in it.get("colls", []) if c in CL and CL[c]["en"]]
        collection = (o["inst_name"] if inst != "commons" else None) or (colls[0] if colls else None)
        art = {
            "id": aid,
            "wikidata": q,
            "title_zh": nm["title_zh"],
            "title_zh_source": nm["title_zh_src"],
            "title_en": nm["title_en"],
            "title_original_source": o.get("title") if inst != "commons" else None,
            "artist_zh": nm["artist_zh"],
            "artist_zh_source": nm["artist_zh_src"],
            "artist_en": nm["artist_en"],
            "artist_display_source": o.get("artist") if inst != "commons" else None,
            "artist_life": life(cr),
            "year": e["year"],
            "date_display": o.get("date") if inst != "commons" else (str(e["year"]) if e["year"] else None),
            "medium": o.get("medium"),
            "dimensions": o.get("dimensions"),
            "collection": collection,
            "collection_wikidata": [c for c in it.get("colls", [])],
            "accession": o.get("accession") or (it.get("invs") or [None])[0],
            "credit_line": o.get("credit"),
            "tags": [],
            "fame_sitelinks": e["sl"],
            "name_status": "draft" if "draft" in str(nm["title_zh_src"]) + str(nm["artist_zh_src"]) else "wikidata",
        }
        asset = {
            "artwork_id": aid,
            "variant": "original",
            "path": d["file"],
            "width": d["file_w"],
            "height": d["file_h"],
            "bytes": d["file_bytes"],
            "sha256": d["file_sha256"],
            "source_institution": o["inst_name"],
            "source_record": o["page"],
            "source_url": d["source_url"],
            "source_format": d["source_format"],
            "source_width": d["source_w"],
            "source_height": d["source_h"],
            "source_bytes": d["source_bytes"],
            "source_sha256": d["source_sha256"],
            "processing": d["processing"],
            "license": o["license"],
            "license_url": o["license_url"],
            "license_tier": o["tier"],
            "retrieved": o["retrieved"],
        }
        artworks.append(art)
        assets.append(asset)
        rows.append({
            "id": aid, "wikidata": q, "file": d["file"],
            "artist_zh": nm["artist_zh"], "title_zh": nm["title_zh"],
            "artist_en": nm["artist_en"], "title_en": nm["title_en"],
            "year": e["year"], "width": d["file_w"], "height": d["file_h"], "mb": round(d["file_bytes"] / 1e6, 2),
            "source": o["inst_name"], "license": o["license"], "source_record": o["page"], "source_url": d["source_url"],
            "sitelinks": e["sl"],
        })

    tiers = collections.Counter(a["license_tier"] for a in assets)
    by_inst = collections.Counter(a["source_institution"] for a in assets)
    manifest = {
        "format": FORMAT,
        "name": "masterpieces-500",
        "generated": datetime.date.today().isoformat(),
        "import_dir": "import",
        "note": "Giornata imports import/ recursively and uses each file name as the title; "
                "this manifest is the provenance and rights record, it is not read by the importer.",
        "counts": {"artworks": len(artworks), "assets": len(assets),
                   "by_source": dict(by_inst), "tier1_institution_open_access": tiers[1], "tier2_commons_public_domain": tiers[2]},
        "rights_policy": {
            "painter_died_on_or_before": 1955,
            "work_dated_on_or_before": 1929,
            "tier1": "the holding institution publishes the image as CC0 / Public Domain Mark",
            "tier2": "Wikimedia Commons file tagged public domain (PD-Art / PD-old); the painting is in the public domain "
                     "and the file is a faithful photographic reproduction",
        },
        "artworks": artworks,
        "assets": assets,
    }
    write_json(ROOT / "manifest.json", manifest)
    with open(ROOT / "manifest.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    # ---- SOURCES.md
    lines = [
        "# 图源与授权清单",
        "",
        f"生成日期 {datetime.date.today().isoformat()}。逐幅的来源记录页、原图地址、校验值和授权写在 [manifest.json](manifest.json) 与 [manifest.csv](manifest.csv)。",
        "",
        "## 汇总",
        "",
        "| 图源 | 幅数 | 授权表述 | 说明 |",
        "| --- | ---: | --- | --- |",
    ]
    notes = {
        "met": "开放 API，`isPublicDomain` 为真才收；图片取 `primaryImage` 原图。",
        "aic": "公共领域作品，经 IIIF 取图；馆方允许名单最大 3000 px。",
        "cma": "开放 API，`share_license_status` 为 CC0；优先取 TIFF 原图并转 JPEG。",
        "nga": "开放数据 `openaccess = 1`；IIIF 最大 4096 px。",
        "rijks": "Linked Art 记录里图像带 Public Domain Mark；IIIF `max`。",
        "commons": "维基共享资源上标为公有领域（PD-Art / PD-old）的文件；取缩略图服务的 3840 px 宽版本（原图服务器对通用客户端限流，宽度不足 3840 px 的文件未收录）。",
    }
    inst_key = {v: k for k, v in S.INST_NAMES.items()}
    lic = {}
    for a in assets:
        lic.setdefault(a["source_institution"], a["license"])
    for name, n in by_inst.most_common():
        k = inst_key.get(name, "")
        shown_lic = lic[name] if k != "commons" else "公有领域（逐幅标注 PD 模板，见各文件页面）"
        lines.append(f"| {name} | {n} | {shown_lic} | {notes.get(k, '')} |")
    lines += [
        "",
        "## 筛选口径",
        "",
        "- 画家卒于 1955 年或更早（保护期 70 年已满），且作品创作年代不晚于 1929 年（美国公有领域门槛为 1930 年前出版，留一年余量）；",
        "- 优先使用馆方明示 CC0 / 公有领域标识的图像（第一层）；馆方图像最长边小于 3000 px，或维基共享资源的文件明显更大时，改用后者（第二层）；",
        "- 第二层只收授权简称为 Public domain / CC0 / PD-* 的文件，排除任何要求署名或相同方式共享的照片授权。",
        "",
        "## 各馆条款",
        "",
        "- The Met：[Open Access](https://www.metmuseum.org/about-the-met/policies-and-documents/open-access)（CC0）",
        "- Art Institute of Chicago：[API 说明](https://api.artic.edu/docs/)；公共领域作品数据与图像为 CC0（`description` 字段为 CC BY 4.0，本包不使用）",
        "- Cleveland Museum of Art：[Open Access](https://www.clevelandart.org/open-access)（CC0）",
        "- National Gallery of Art：[Free Images and Open Access](https://www.nga.gov/artworks/free-images-and-open-access)（CC0）",
        "- Rijksmuseum：[Public Domain Mark 1.0](https://creativecommons.org/publicdomain/mark/1.0/)，数据 [CC0](https://creativecommons.org/publicdomain/zero/1.0/)",
        "- Wikimedia Commons：[Commons:Reuse of PD-Art photographs](https://commons.wikimedia.org/wiki/Commons:Reuse_of_PD-Art_photographs)",
        "",
    ]
    (ROOT / "SOURCES.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"manifest: {len(artworks)} artworks; by source {dict(by_inst)}; tier1={tiers[1]} tier2={tiers[2]}")


if __name__ == "__main__":
    main()
