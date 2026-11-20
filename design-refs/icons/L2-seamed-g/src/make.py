"""L2 两天的 G (logo-design concept C). Arch G stroke 28 (256 grid) x4 -> 1024; one plaster seam cuts the base."""
import sys; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import LineString
k = 4
P = lambda pts: [(x * k, y * k) for x, y in pts]
top = arc_pts((177, 70.9), (64, 112), 64, 0, 0)
bl = arc_pts((64, 180), (88, 204), 24, 0, 0)
br = arc_pts((168, 204), (192, 180), 24, 0, 0)
centre = P(top + bl + br + [(192, 144), (136, 144)])
g = LineString(centre).buffer(14 * k, cap_style="flat", join_style="mitre", mitre_limit=2)
seam = P(arc_pts((100, 256), (132, 120), 160, 0, 1))
region = poly(seam + [(132 * k, 120 * k), (300 * k, 120 * k), (300 * k, 300 * k), (100 * k, 300 * k)])
GAP = 40
old = g.difference(region.buffer(GAP / 2))
today = g.intersection(region.buffer(-GAP / 2))
write("layer-days.svg", svg([(old, "#2A241D")]))
write("layer-today.svg", svg([(today, "#D4502E")]))
write("flat-light.svg", svg([(old, "#2A241D"), (today, "#D4502E")], bg="#EFE9DF"))
write("flat-dark.svg", svg([(old, "#ECE6DC"), (today, "#E8785D")], bg="#161412"))
print("ok", old.bounds, today.bounds)
