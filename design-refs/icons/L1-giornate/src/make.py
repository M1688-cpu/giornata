"""L1 日出一块 (logo-design concept A). Run: venv/bin/python make.py <tools-dir>"""
import sys, math; sys.path.insert(0, sys.argv[1])
from geom import *
s = 1024 / 192; T = lambda x, y: ((x - 32) * s, (y - 32) * s)   # 256-design -> full-bleed canvas
G = 36                                                           # seam gap on the 1024 canvas
pad = 80
horizon = arc_pts(T(14, 150.6), T(242, 129.4), 360 * s, 0, 1)
sky = poly([(-pad, -pad), (C + pad, -pad)] + horizon[::-1])
ground = poly(horizon + [(C + pad, C + pad), (-pad, C + pad)])
up = arc_pts(T(82, 14), T(90.4, 132), 320 * s, 0, 0)
low = arc_pts(T(182.4, 118), T(171, 242), 380 * s, 0, 0)
sky_l = sky.intersection(poly([(-pad, -pad)] + up + [(-pad, C + pad)]))
sky_r = sky.difference(sky_l)
gr_l = ground.intersection(poly([(-pad, -pad)] + low + [(-pad, C + pad)]))
gr_r = ground.difference(gr_l)
hx = T(160, 0)[0]
hy = min(horizon, key=lambda p: abs(p[0] - hx))[1]
sun = disc(hx, hy, 34 * s).intersection(sky)
sky_r = sky_r.difference(disc(hx, hy, 34 * s))
patches = [x.intersection(CANVAS.buffer(pad)) for x in gap([sky_l, sky_r, gr_l, gr_r], G)]
sun = sun.buffer(-G / 2, join_style="round")
light = ["#F4EFE6", "#EAE2D4", "#E3DACA", "#EDE6DA"]
for i, (p, f) in enumerate(zip(patches, light)): write(f"layer-plaster-{i+1}.svg", svg([(p, f)]))
write("layer-sun.svg", svg([(sun, "#D4502E")]))
write("flat-light.svg", svg([(p, f) for p, f in zip(patches, light)] + [(sun, "#D4502E")], bg="#B9A98F"))
dark = ["#3B352D", "#332E27", "#2D2923", "#37322A"]
write("flat-dark.svg", svg([(p, f) for p, f in zip(patches, dark)] + [(sun, "#E8785D")], bg="#141210"))
print("ok", [round(p.area) for p in patches], round(sun.area))
