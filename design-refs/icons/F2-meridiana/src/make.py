"""F2 日晷 (freestyle). An Italian wall sundial (meridiana) painted in fresco: ochre plaster, seven hour lines in a fan,
a painted dial band with ticks, a short iron gnomon pointing down, light from the upper left, its shadow lying on the 1 pm line."""
import sys, math; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import LineString, box as B
ox, oy = 512, 300
R0, R1 = 110, 462
ang = [90 + a for a in (-45, -30, -15, 0, 15, 30, 45)]
P = lambda a, r: (ox + r * math.cos(math.radians(a)), oy + r * math.sin(math.radians(a)))
seg = lambda a, r0, r1, w: LineString([P(a, r0), P(a, r1)]).buffer(w, cap_style="flat")
lines = unary_union([seg(a, R0, R1, 10) for a in ang])
band = disc(ox, oy, R1 + 50).difference(disc(ox, oy, R1 + 10)).intersection(poly([(ox, oy), P(30, 2000), P(150, 2000)]))
dots = unary_union([disc(*P(a, R1 + 31), 9) for a in ang])
band = band.difference(dots.buffer(6))
hub = disc(ox, oy, 30)
shadow = LineString([P(75, 26), P(75, 400)]).buffer(18, cap_style="round")
gnomon = LineString([(ox, oy), (ox, oy + 190)]).buffer(17, cap_style="round").union(disc(ox, oy, 30))
sun = disc(236, 250, 70)
plaster, ink = "#E2C49A", "#73492A"
write("layer-lines.svg", svg([(lines.union(band), ink)]))
write("layer-shadow.svg", svg([(shadow, "#3B2412")]))
write("layer-gnomon.svg", svg([(gnomon, "#2A2622")]))
write("layer-sun.svg", svg([(sun, "#D4502E")]))
print("ok")
