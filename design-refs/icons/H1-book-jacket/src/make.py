"""H1 书衣 (huashu-design candidate 6, 民国书衣). Paper ground, double rule, blank title slip with a vermilion seal, flat ink mountains with snow caps, water lines.
Layers: frame+water (flat print, no glass), slip, mountains, snow, seal."""
import sys; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import box as B
INK, PAPER, SLIP, RED = "#1E1B17", "#D5C8A4", "#F3EBD7", "#B3301E"
def ring(x0, y0, x1, y1, w): return B(x0, y0, x1, y1).difference(B(x0 + w, y0 + w, x1 - w, y1 - w))
frame = ring(92, 92, 932, 932, 14).union(ring(124, 124, 900, 900, 7))
slip = B(196, 176, 344, 650)
slip_edge = ring(188, 168, 352, 658, 8)
# mountains: two flat peaks, slopes at 45 deg (left) and ~40 deg, sitting on the water line y=770
mount = poly([(420, 770), (612, 578), (700, 666), (780, 586), (900, 706), (900, 770)])
snow = unary_union([poly([(612, 578), (556, 634), (668, 634)]), poly([(780, 586), (738, 628), (822, 628)])])
mount_ink = mount.difference(snow.buffer(0.01))
water = unary_union([B(124, y, 900, y + 14) for y in (790, 832, 874)])
# seal: 白文 square seal, 140, the pictograph 日 carved out (outer box + centre bar), overlapping the slip's lower end
sx, sy, S, w = 202, 560, 140, 16
carve = B(sx + 30, sy + 26, sx + S - 30, sy + S - 26).difference(B(sx + 30 + w, sy + 26 + w, sx + S - 30 - w, sy + S - 26 - w)) \
    .union(B(sx + 30, sy + S / 2 - w / 2, sx + S - 30, sy + S / 2 + w / 2))
seal = B(sx, sy, sx + S, sy + S).difference(carve)
from shapely import affinity
K = lambda g: affinity.scale(g, 0.9, 0.9, origin=(512, 512))
frame, water, slip, slip_edge, mount_ink, snow, seal = map(K, (frame, water, slip, slip_edge, mount_ink, snow, seal))
pr = unary_union([frame, water])
for n, g, c in (("print", pr, INK), ("slip", slip, SLIP), ("slip-edge", slip_edge, INK), ("mount", mount_ink, INK), ("snow", snow, SLIP), ("seal", seal, RED)):
    write(f"layer-{n}.svg", svg([(g, c)]))
write("flat-light.svg", svg([(pr, INK), (slip, SLIP), (slip_edge, INK), (mount_ink, INK), (snow, SLIP), (seal, RED)], bg=PAPER))
write("flat-dark.svg", svg([(pr, "#CBBE9C"), (slip, "#2B2822"), (slip_edge, "#CBBE9C"), (mount_ink, "#CBBE9C"), (snow, "#2B2822"), (seal, "#D9543B")], bg="#1B1915"))
