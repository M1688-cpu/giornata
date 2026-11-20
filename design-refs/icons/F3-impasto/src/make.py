"""F3 一笔 (freestyle). One broad, loaded stroke of vermilion oil paint dragged across linen canvas, rising gently left to right.
Square start where the brush landed, bristle grooves along the stroke, the tail splitting into dry-brush fingers."""
import sys, math; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import LineString, Polygon, box as B
N = 200
path = arc_pts((150, 640), (884, 470), 1700, 0, 1, n=N)
def nrm(i):
    (x0, y0), (x1, y1) = path[max(0, i - 1)], path[min(N, i + 1)]
    l = math.hypot(x1 - x0, y1 - y0); return (-(y1 - y0) / l, (x1 - x0) / l)
def w(t): return 250 - 40 * t + 10 * math.sin(t * 9)          # slight swell and wobble
def at(i, off):
    t = i / N; nx, ny = nrm(i); return (path[i][0] + nx * off * w(t) / 2, path[i][1] + ny * off * w(t) / 2)
upper = [at(i, -1) for i in range(N + 1)]; lower = [at(i, 1) for i in range(N + 1)]
stroke = Polygon(upper + lower[::-1]).buffer(0)
stroke = stroke.buffer(22, join_style="round").buffer(-22, join_style="round")    # soften corners a little, keep the square start
# dry-brush tail: five fingers separated by tapering gaps that open from t=0.6
cuts = []
for k, (off, t0) in enumerate(((-0.66, 0.78), (-0.3, 0.57), (0.1, 0.70), (0.52, 0.63))):
    pts = [at(i, off) for i in range(int(N * t0), N + 1)]
    for j in range(len(pts) - 1):
        f = j / (len(pts) - 1)
        cuts.append(LineString(pts[j:j + 2]).buffer(2 + (14 + 8 * (k % 3)) * f ** 1.3, cap_style="round"))
paint = stroke.difference(unary_union(cuts)).buffer(0)
# end of the fingers: ragged — trim the last few % unevenly
paint = paint.difference(unary_union([disc(*at(N, o), 30 + 22 * (k % 2)) for k, o in enumerate((-0.85, -0.45, -0.05, 0.32, 0.72))]))
def groove(off, spans, r):
    segs = [LineString([at(i, off + 0.03 * math.sin(i / 11 + off * 7)) for i in range(int(N * a), int(N * b))]).buffer(r, cap_style="round") for a, b in spans]
    return unary_union(segs)
light = unary_union([groove(-0.74, ((0.05, 0.31), (0.38, 0.62)), 5), groove(-0.12, ((0.12, 0.47),), 4), groove(0.4, ((0.03, 0.2), (0.27, 0.58)), 5)]).intersection(paint)
dark = unary_union([groove(-0.44, ((0.09, 0.4), (0.46, 0.7)), 4), groove(0.2, ((0.06, 0.52),), 4), groove(0.7, ((0.14, 0.36),), 4)]).intersection(paint)
weave = unary_union([B(0, y, 1024, y + 3) for y in range(0, 1024, 14)] + [B(x, 0, x + 3, 1024) for x in range(0, 1024, 14)])
write("layer-weave.svg", svg([(weave, "#D8CDBB")]))
write("layer-paint.svg", svg([(paint, "#D4502E")]))
write("layer-ridges-light.svg", svg([(light, "#E46A43")]))
write("layer-ridges-dark.svg", svg([(dark, "#BC4428")]))
print("ok", [round(v) for v in paint.bounds])
