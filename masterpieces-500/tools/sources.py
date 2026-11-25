#!/usr/bin/env python3
"""Source adapters: each turns a museum / Commons record into an "option".

An option describes one lawful way to obtain one image of one artwork:

  tier      1 = institution states CC0 / Public Domain Mark for the image
            2 = Wikimedia Commons file tagged public domain (PD-Art / PD-old)
  inst      met | aic | cma | nga | rijks | commons
  w, h      pixel size of the best source image (None when unknown)
  fetch     how to get it: mode + url (+ IIIF base) + ext
  eff_long  predicted long edge of the file we will keep (after server caps and
            the CAP below), used to compare options

Nothing here downloads image bodies except the small Range probes.
"""
from __future__ import annotations

import csv
import datetime
import hashlib
import json
import re
import threading
import urllib.parse

from common import CACHE, HttpError, download, get_json, request

CAP = 8192                       # we never keep more than this on the long edge
AIC_CAP = 3000                   # AIC's IIIF allowlist refuses anything larger
NGA_CAP = 4096                   # NGA's IIIF server returns at most 4096 px (measured)
RIJKS_CAP = 7000                 # IIIF "max" is area-limited (~42 MP); measured later
COMMONS_THUMB = 3840             # largest thumbnail Commons serves
COMMONS_ORIG_MAX_BYTES = 40 * 1024 * 1024
TODAY = datetime.date.today().isoformat()

LICENSES = {
    "met": ("CC0 1.0 (The Met Open Access)", "https://www.metmuseum.org/about-the-met/policies-and-documents/open-access"),
    "aic": ("CC0 1.0 (Art Institute of Chicago, public-domain work)", "https://creativecommons.org/publicdomain/zero/1.0/"),
    "cma": ("CC0 1.0 (Cleveland Museum of Art Open Access)", "https://www.clevelandart.org/open-access"),
    "nga": ("CC0 1.0 (National Gallery of Art Open Access)", "https://www.nga.gov/artworks/free-images-and-open-access"),
    "rijks": ("Public Domain Mark 1.0 (Rijksmuseum)", "https://creativecommons.org/publicdomain/mark/1.0/"),
}
INST_NAMES = {
    "met": "The Metropolitan Museum of Art",
    "aic": "Art Institute of Chicago",
    "cma": "Cleveland Museum of Art",
    "nga": "National Gallery of Art, Washington",
    "rijks": "Rijksmuseum",
    "commons": "Wikimedia Commons",
}


def _cap_long(w, h, cap):
    if not w or not h:
        return None
    return min(max(int(w), int(h)), cap)


def _int(x):
    try:
        return int(float(x))
    except (TypeError, ValueError):
        return None


def jpeg_dims(buf: bytes):
    """(width, height) from the first SOF marker, or None."""
    if buf[:2] != b"\xff\xd8":
        return None
    i, n = 2, len(buf)
    while i + 9 < n:
        if buf[i] != 0xFF:
            i += 1
            continue
        m = buf[i + 1]
        if m == 0xFF:
            i += 1
            continue
        if m in (0xD8, 0x01) or 0xD0 <= m <= 0xD7:
            i += 2
            continue
        seg = int.from_bytes(buf[i + 2 : i + 4], "big")
        if m in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            return int.from_bytes(buf[i + 7 : i + 9], "big"), int.from_bytes(buf[i + 5 : i + 7], "big")
        i += 2 + seg
    return None


def probe_jpeg(url: str, nbytes: int = 393216):
    """Range-probe a remote JPEG: ((w, h) | None, total_bytes | None)."""
    try:
        status, hdrs, body = request(url, headers={"Range": f"bytes=0-{nbytes - 1}"}, max_read=nbytes, retries=3)
    except HttpError:
        return None, None
    total = None
    cr = hdrs.get("content-range", "")
    if "/" in cr and cr.rsplit("/", 1)[1].isdigit():
        total = int(cr.rsplit("/", 1)[1])
    elif status == 200 and hdrs.get("content-length", "").isdigit():
        total = int(hdrs["content-length"])
    return jpeg_dims(body), total


def base_option(inst: str, source_id: str, page: str, api: str) -> dict:
    lic, lic_url = LICENSES.get(inst, ("", ""))
    return {
        "tier": 2 if inst == "commons" else 1,
        "inst": inst,
        "inst_name": INST_NAMES[inst],
        "source_id": str(source_id),
        "page": page,
        "api": api,
        "license": lic,
        "license_url": lic_url,
        "retrieved": TODAY,
    }


# --------------------------------------------------------------------- Met
MET_API = "https://collectionapi.metmuseum.org/public/collection/v1"


def met_by_id(oid) -> dict | None:
    url = f"{MET_API}/objects/{oid}"
    try:
        rec = get_json(url)
    except HttpError:
        return None
    if not rec.get("isPublicDomain") or not rec.get("primaryImage"):
        return None
    img = rec["primaryImage"]
    dims, total = probe_jpeg(img)
    o = base_option("met", rec["objectID"], rec.get("objectURL") or f"https://www.metmuseum.org/art/collection/search/{oid}", url)
    w, h = dims if dims else (None, None)
    o.update(
        title=rec.get("title"),
        artist=rec.get("artistDisplayName"),
        date=rec.get("objectDate"),
        date_end=_int(rec.get("objectEndDate")),
        medium=rec.get("medium"),
        dimensions=rec.get("dimensions"),
        credit=rec.get("creditLine"),
        accession=rec.get("accessionNumber"),
        classification=rec.get("classification") or rec.get("objectName"),
        w=w,
        h=h,
        fetch={"mode": "direct", "url": img, "ext": "jpg", "bytes": total},
        eff_long=_cap_long(w, h, CAP),
    )
    return o


def met_by_accession(acc: str) -> dict | None:
    try:
        res = get_json(f"{MET_API}/search?hasImages=true&q={urllib.parse.quote(acc)}")
    except HttpError:
        return None
    for oid in (res.get("objectIDs") or [])[:8]:
        try:
            rec = get_json(f"{MET_API}/objects/{oid}")
        except HttpError:
            continue
        if rec.get("accessionNumber") == acc:
            return met_by_id(oid)
    return None


# --------------------------------------------------------------------- AIC
AIC_API = "https://api.artic.edu/api/v1"
AIC_FIELDS = (
    "id,title,is_public_domain,image_id,thumbnail,artist_display,date_display,date_start,date_end,"
    "medium_display,dimensions,credit_line,main_reference_number,classification_title,artwork_type_title"
)


def _aic_option(rec: dict, api: str) -> dict | None:
    if not rec.get("is_public_domain") or not rec.get("image_id"):
        return None
    th = rec.get("thumbnail") or {}
    w, h = _int(th.get("width")), _int(th.get("height"))
    aid = rec["id"]
    o = base_option("aic", aid, f"https://www.artic.edu/artworks/{aid}", api)
    long_edge = _cap_long(w, h, AIC_CAP)
    iiif = f"https://www.artic.edu/iiif/2/{rec['image_id']}"
    o.update(
        title=rec.get("title"),
        artist=rec.get("artist_display"),
        date=rec.get("date_display"),
        date_end=_int(rec.get("date_end")),
        medium=rec.get("medium_display"),
        dimensions=rec.get("dimensions"),
        credit=rec.get("credit_line"),
        accession=rec.get("main_reference_number"),
        classification=rec.get("classification_title") or rec.get("artwork_type_title"),
        w=w,
        h=h,
        fetch={
            "mode": "iiif",
            "iiif_base": iiif,
            "url": f"{iiif}/full/!{AIC_CAP},{AIC_CAP}/0/default.jpg",
            "ext": "jpg",
            "bytes": None,
        },
        eff_long=long_edge,
    )
    return o


def aic_by_id(aid) -> dict | None:
    url = f"{AIC_API}/artworks/{aid}?fields={AIC_FIELDS}"
    try:
        rec = get_json(url)["data"]
    except (HttpError, KeyError):
        return None
    return _aic_option(rec, url)


def aic_by_ref(ref: str) -> dict | None:
    url = (
        f"{AIC_API}/artworks/search?query[term][main_reference_number]={urllib.parse.quote(ref)}"
        f"&fields={AIC_FIELDS}&limit=3"
    )
    try:
        data = get_json(url)["data"]
    except (HttpError, KeyError):
        return None
    for rec in data:
        if rec.get("main_reference_number") == ref:
            return _aic_option(rec, url)
    return None


# --------------------------------------------------------------------- CMA
CMA_API = "https://openaccess-api.clevelandart.org/api/artworks"


def _cma_option(rec: dict, api: str) -> dict | None:
    if rec.get("share_license_status") != "CC0":
        return None
    imgs = rec.get("images") or {}
    full, prt = imgs.get("full"), imgs.get("print")
    pick = None
    if full and full.get("url"):
        fw, fh = _int(full.get("width")), _int(full.get("height"))
        fb = _int(full.get("filesize"))
        pw = _int((prt or {}).get("width")) or 0
        ph = _int((prt or {}).get("height")) or 0
        # the TIFF is only worth it when it is clearly larger than the print JPEG
        if fw and fh and max(fw, fh) > 1.25 * max(pw, ph, 1) and (fb or 0) <= 160 * 1024 * 1024:
            pick = ("cma-tiff", full, fw, fh, fb)
    if pick is None and prt and prt.get("url"):
        pick = ("direct", prt, _int(prt.get("width")), _int(prt.get("height")), _int(prt.get("filesize")))
    if pick is None:
        return None
    mode, im, w, h, nbytes = pick
    cid = rec["id"]
    o = base_option("cma", cid, rec.get("url") or f"https://clevelandart.org/art/{rec.get('accession_number')}", api)
    ext = "tif" if im["url"].lower().endswith(".tif") else "jpg"
    cre = rec.get("creators") or []
    o.update(
        title=rec.get("title"),
        artist=cre[0].get("description") if cre else None,
        date=rec.get("creation_date"),
        date_end=_int(rec.get("creation_date_latest")),
        medium=rec.get("technique"),
        dimensions=rec.get("measurements"),
        credit=rec.get("creditline"),
        accession=rec.get("accession_number"),
        classification=rec.get("type"),
        w=w,
        h=h,
        fetch={"mode": mode, "url": im["url"], "ext": ext, "bytes": nbytes},
        eff_long=_cap_long(w, h, CAP),
    )
    return o


def cma_by_id(cid) -> dict | None:
    url = f"{CMA_API}/{cid}"
    try:
        rec = get_json(url)["data"]
    except (HttpError, KeyError, TypeError):
        return None
    return _cma_option(rec, url)


def cma_by_accession(acc: str) -> dict | None:
    url = f"{CMA_API}/?q={urllib.parse.quote(acc)}&has_image=1&limit=6"
    try:
        data = get_json(url)["data"]
    except (HttpError, KeyError):
        return None
    for rec in data:
        if rec.get("accession_number") == acc:
            return _cma_option(rec, url)
    return None


# --------------------------------------------------------------------- NGA
NGA_RAW = "https://raw.githubusercontent.com/NationalGalleryOfArt/opendata/main/data/"
_NGA = None


def nga_index():
    """Index of NGA open data: paintings by Wikidata ID / object ID / accession."""
    global _NGA
    if _NGA is not None:
        return _NGA
    d = CACHE / "nga"
    for name in ("objects.csv", "published_images.csv"):
        if not (d / name).exists():
            download(NGA_RAW + name, d / name)
    csv.field_size_limit(10**9)
    images: dict[str, list] = {}
    with open(d / "published_images.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r.get("openaccess") == "1":
                images.setdefault(r["depictstmsobjectid"], []).append(r)
    by_qid, by_id, by_acc = {}, {}, {}
    with open(d / "objects.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r.get("classification") != "Painting":
                continue
            if r["objectid"] not in images:
                continue
            r["_images"] = images[r["objectid"]]
            by_id[r["objectid"]] = r
            by_acc[r["accessionnum"]] = r
            if r.get("wikidataid"):
                by_qid[r["wikidataid"]] = r
    _NGA = {"qid": by_qid, "id": by_id, "acc": by_acc}
    return _NGA


def _nga_option(r: dict) -> dict | None:
    ims = sorted(
        r["_images"],
        key=lambda x: (x.get("viewtype") != "primary", _int(x.get("sequence")) or 0),
    )
    im = ims[0]
    w, h = _int(im.get("width")), _int(im.get("height"))
    mp = _int(im.get("maxpixels"))
    cap = min(NGA_CAP, mp) if mp else NGA_CAP
    oid = r["objectid"]
    o = base_option("nga", oid, f"https://www.nga.gov/artworks/{oid}", f"{NGA_RAW}objects.csv")
    iiif = im["iiifurl"]
    o.update(
        title=r.get("title"),
        artist=r.get("attribution"),
        date=r.get("displaydate"),
        date_end=_int(r.get("endyear")),
        medium=r.get("medium"),
        dimensions=(r.get("dimensions") or "").splitlines()[0] if r.get("dimensions") else None,
        credit=r.get("creditline"),
        accession=r.get("accessionnum"),
        classification=r.get("classification"),
        w=w,
        h=h,
        fetch={
            "mode": "iiif",
            "iiif_base": iiif,
            "url": f"{iiif}/full/!{cap},{cap}/0/default.jpg",
            "ext": "jpg",
            "bytes": None,
        },
        eff_long=_cap_long(w, h, cap),
    )
    return o


def nga_lookup(qid=None, nga_id=None, accession=None) -> dict | None:
    ix = nga_index()
    r = (qid and ix["qid"].get(qid)) or (nga_id and ix["id"].get(str(nga_id))) or (accession and ix["acc"].get(accession))
    return _nga_option(r) if r else None


# ------------------------------------------------------------------ Rijks
RIJKS_SEARCH = "https://data.rijksmuseum.nl/search/collection?objectNumber="
LD = {"Accept": "application/ld+json"}


def _names(obj: dict):
    en = nl = None
    for n in obj.get("identified_by", []):
        if n.get("type") != "Name":
            continue
        langs = {l.get("id", "") for l in n.get("language", [])}
        if "http://vocab.getty.edu/aat/300388277" in langs and en is None:
            en = n.get("content")
        if "http://vocab.getty.edu/aat/300388256" in langs and nl is None:
            nl = n.get("content")
    return en, nl


def rijks_by_number(num: str) -> dict | None:
    try:
        s = get_json(RIJKS_SEARCH + urllib.parse.quote(num), headers=LD)
        ids = [x["id"] for x in s.get("orderedItems", [])]
        if not ids:
            return None
        obj_url = ids[0]
        obj = get_json(obj_url, headers=LD)
        vi_url = obj["shows"][0]["id"]
        vis = get_json(vi_url, headers=LD)
        pdm = any(
            "publicdomain/mark" in (c.get("id") or "")
            for r in vis.get("subject_to", [])
            for c in r.get("classified_as", [])
        )
        if not pdm:
            return None
        do_url = vis["digitally_shown_by"][0]["id"]
        do = get_json(do_url, headers=LD)
        access = do["access_point"][0]["id"]
        base = access.split("/full/")[0]
        info = get_json(base + "/info.json")
    except (HttpError, KeyError, IndexError, TypeError):
        return None
    w, h = _int(info.get("width")), _int(info.get("height"))
    en, nl = _names(obj)
    o = base_option("rijks", num, f"https://www.rijksmuseum.nl/en/collection/{urllib.parse.quote(num)}", obj_url)
    o.update(
        title=en or nl,
        title_nl=nl,
        artist=None,
        date=None,
        date_end=None,
        medium=None,
        dimensions=None,
        credit=None,
        accession=num,
        classification="painting",
        w=w,
        h=h,
        fetch={"mode": "iiif-max", "iiif_base": base, "url": f"{base}/full/max/0/default.jpg", "ext": "jpg", "bytes": None},
        eff_long=_cap_long(w, h, RIJKS_CAP),
    )
    return o


# ---------------------------------------------------------------- Commons
COMMONS_API = "https://commons.wikimedia.org/w/api.php"
PD_NAMES = ("public domain", "cc0", "pd-")
META_FILTER = "LicenseShortName|License|UsageTerms|Artist|Credit|ImageDescription|Restrictions|Copyrighted|Categories|ObjectName|DateTimeOriginal"


_CC: dict | None = None
_CC_LOCK = threading.Lock()
_CC_PATH = CACHE / "commons_info.json"


def commons_infos(names: list[str]) -> dict[str, dict]:
    """Batch imageinfo for Commons file names (without the 'File:' prefix).

    Results live in cache/commons_info.json (name -> record, or {"missing": true}),
    so each file is asked about once. Calls are serialised under a lock: the
    Commons API throttles parallel clients (HTTP 429).
    """
    global _CC
    with _CC_LOCK:
        if _CC is None:
            _CC = json.loads(_CC_PATH.read_text(encoding="utf-8")) if _CC_PATH.exists() else {}
        cache = _CC
        missing = [n for n in dict.fromkeys(names) if n not in cache]
        for i in range(0, len(missing), 40):
            part = missing[i : i + 40]
            params = {
                "action": "query",
                "format": "json",
                "formatversion": "2",
                "prop": "imageinfo",
                "iiprop": "url|size|mime|sha1|extmetadata",
                "iiextmetadatafilter": META_FILTER,
                "titles": "|".join("File:" + n for n in part),
            }
            url = COMMONS_API + "?" + urllib.parse.urlencode(params)
            try:
                res = get_json(url, cache=False)
            except HttpError:
                break  # leave the rest unknown; a later run asks again
            norm = {n["from"]: n["to"] for n in res.get("query", {}).get("normalized", [])}
            pages = {p["title"]: p for p in res.get("query", {}).get("pages", [])}
            for n in part:
                title = norm.get("File:" + n, "File:" + n)
                p = pages.get(title)
                if not p or p.get("missing") or not p.get("imageinfo"):
                    cache[n] = {"missing": True}
                else:
                    cache[n] = {"title": title, "info": p["imageinfo"][0]}
            _CC_PATH.write_text(json.dumps(cache, ensure_ascii=False), encoding="utf-8")
        return {n: cache[n] for n in names if n in cache and not cache[n].get("missing")}


def commons_plan(fname: str, w, h, mime, size=None) -> tuple[dict, int | None]:
    """How to fetch a Commons image.

    * at least 3840 px wide: the 3840 px thumbnail straight from thumb.wikimedia.org
      (the Special:FilePath redirect and upload.wikimedia.org answer our generic
      client with HTTP 429 for big files, the thumbnail host does not);
    * narrower: there is no such thumbnail, so take the original from
      upload.wikimedia.org (small files; slower, may need retries).
    """
    if mime != "image/jpeg":  # PNG / TIFF thumbnails use other file names; not worth the special cases
        return {"mode": "commons-unavailable", "url": None, "ext": "jpg", "bytes": None}, None
    n = fname.replace(" ", "_")
    md5 = hashlib.md5(n.encode()).hexdigest()
    q = urllib.parse.quote(n, safe="")
    ext = "jpg" if mime == "image/jpeg" else (mime.split("/")[-1] if mime else "jpg")
    if w and h and w >= COMMONS_THUMB:
        th = round(COMMONS_THUMB * h / w)
        fetch = {"mode": "commons-thumb", "ext": ext, "bytes": None,
                 "url": f"https://thumb.wikimedia.org/wikipedia/commons/thumb/{md5[0]}/{md5[:2]}/{q}/{COMMONS_THUMB}px-{q}"}
        return fetch, _cap_long(COMMONS_THUMB, th, CAP)
    if w and h and (size or 0) <= COMMONS_ORIG_MAX_BYTES:
        fetch = {"mode": "commons-original", "ext": ext, "bytes": size,
                 "url": f"https://upload.wikimedia.org/wikipedia/commons/{md5[0]}/{md5[:2]}/{q}"}
        return fetch, _cap_long(w, h, CAP)
    return {"mode": "commons-unavailable", "url": None, "ext": ext, "bytes": None}, None


def commons_option(name: str, rec: dict) -> dict | None:
    info = rec["info"]
    md = info.get("extmetadata", {})

    def mv(k):
        return (md.get(k) or {}).get("value", "")

    lic = mv("LicenseShortName")
    copyrighted = str(mv("Copyrighted")).lower()
    cats = mv("Categories")
    if copyrighted == "true" or mv("Restrictions"):
        return None
    if not (lic.lower().startswith(PD_NAMES) or "PD-Art" in cats or "PD-old" in cats):
        return None
    if re.search(r"cc[- ]by|gfdl|attribution", lic, re.I):
        return None  # extra conditions on the photograph: leave to other sources
    w, h = info.get("width"), info.get("height")
    mime, size = info.get("mime"), info.get("size") or 0
    title = rec["title"]
    page = "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(title.replace(" ", "_"))
    fname = name.replace(" ", "_")
    o = base_option("commons", fname, page, COMMONS_API)
    o["license"] = f"{lic or 'Public domain'} (Wikimedia Commons: public-domain work, faithful reproduction)"
    o["license_url"] = page
    fetch, eff = commons_plan(fname, w, h, mime, size)
    # Commons descriptions are wiki markup full of hidden label templates; titles,
    # dates and artists come from Wikidata instead (see 04_select.py).
    o.update(
        title=None,
        artist=None,
        date=None,
        date_end=None,
        medium=None,
        dimensions=None,
        credit=None,
        accession=None,
        classification="painting",
        w=w,
        h=h,
        mime=mime,
        orig_bytes=size,
        sha1=info.get("sha1"),
        restrictions=mv("Restrictions") or None,
        fetch=fetch,
        eff_long=eff,
    )
    return o
