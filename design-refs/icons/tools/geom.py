"""Small geometry helpers for icon layers (shapely). Canvas 1024, y down."""
import math
from shapely.geometry import Polygon, MultiPolygon, Point, box, LineString
from shapely.ops import unary_union

C = 1024
CANVAS = box(0, 0, C, C)

def arc_center(p0, p1, r, large, sweep):
    (x1, y1), (x2, y2) = p0, p1
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    d2 = dx * dx + dy * dy
    r = max(r, math.sqrt(d2))
    s = math.sqrt(max(0, (r * r - d2) / d2))
    if large == sweep: s = -s
    cx = s * dy + (x1 + x2) / 2
    cy = -s * dx + (y1 + y2) / 2
    return cx, cy, r

def arc_pts(p0, p1, r, large=0, sweep=1, n=96):
    cx, cy, r = arc_center(p0, p1, r, large, sweep)
    a0 = math.atan2(p0[1] - cy, p0[0] - cx); a1 = math.atan2(p1[1] - cy, p1[0] - cx)
    da = a1 - a0
    if sweep and da < 0: da += 2 * math.pi
    if not sweep and da > 0: da -= 2 * math.pi
    return [(cx + r * math.cos(a0 + da * i / n), cy + r * math.sin(a0 + da * i / n)) for i in range(n + 1)]

def disc(cx, cy, r, n=256):
    return Point(cx, cy).buffer(r, quad_segs=n // 4)

def poly(pts):
    return Polygon(pts).buffer(0)

def gap(geoms, g):
    """Erode each region by g/2 so neighbours are separated by a gap g."""
    return [x.buffer(-g / 2, join_style="round", quad_segs=32) for x in geoms]

def to_d(geom, nd=1):
    if geom.is_empty: return ""
    polys = geom.geoms if isinstance(geom, MultiPolygon) else [geom]
    out = []
    def ring(coords):
        c = list(coords)[:-1]
        return "M" + " L".join(f"{round(x, nd)},{round(y, nd)}" for x, y in c) + " Z"
    for p in polys:
        out.append(ring(p.exterior.coords))
        out += [ring(h.coords) for h in p.interiors]
    return " ".join(out)

def svg(layers, size=C, bg=None):
    """layers: list of (geom_or_d, fill). Returns svg text."""
    body = []
    if bg: body.append(f'<rect width="{size}" height="{size}" fill="{bg}"/>')
    for g, fill in layers:
        d = g if isinstance(g, str) else to_d(g)
        body.append(f'<path fill="{fill}" fill-rule="evenodd" d="{d}"/>')
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}" width="{size}" height="{size}">' + "".join(body) + "</svg>"

def write(path, text):
    open(path, "w").write(text)
