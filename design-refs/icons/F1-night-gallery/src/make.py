"""F1 夜展 (freestyle). Night wall (夜展 #0B0D14), a spotlight cone, a pool of light, one small gold-framed canvas."""
import sys; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import box as B
cx = 512
frame_o = B(372, 430, 652, 780)          # 4:5 portrait, slightly below centre (light comes from above)
frame_i = B(404, 462, 620, 748)
frame = frame_o.difference(frame_i)
canvas = frame_i
cone = poly([(462, -20), (562, -20), (760, 860), (264, 860)])
grad = lambda gid, stops: f'<defs><linearGradient id="{gid}" x1="0" y1="0" x2="0" y2="1">' + "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops) + '</linearGradient></defs>'
def svg_grad(geom, gid, stops):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{grad(gid, stops)}<path fill="url(#{gid})" d="{to_d(geom)}"/></svg>'
pool = disc(cx, 610, 330).intersection(B(0, 300, 1024, 1024))
write("layer-cone.svg", svg_grad(cone, "c", [(0, "#FFF6E0", 0.0), (0.25, "#FFF6E0", 0.10), (1, "#FFF6E0", 0.20)]))
write("layer-pool.svg", f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs><radialGradient id="p" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFF1D2" stop-opacity="0.32"/><stop offset="1" stop-color="#FFF1D2" stop-opacity="0"/></radialGradient></defs><ellipse cx="512" cy="600" rx="360" ry="330" fill="url(#p)"/></svg>')
write("layer-frame.svg", svg([(frame, "#D1AB62")]))
# canvas: a tiny 'Impression, Sunrise' — grey-teal field, an orange sun, its broken reflection on the water
reflect = "".join(f'<rect x="{548 - w / 2}" y="{y}" width="{w}" height="9" rx="4.5" fill="#E07A45" opacity="{o}"/>' for y, w, o in ((640, 40, 0.9), (664, 30, 0.75), (688, 20, 0.6)))
write("layer-canvas.svg", f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs><linearGradient id="k" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7D9294"/><stop offset="0.55" stop-color="#53696C"/><stop offset="1" stop-color="#2E3F45"/></linearGradient></defs><path fill="url(#k)" d="{to_d(canvas)}"/><circle cx="548" cy="590" r="24" fill="#EE7B3E"/>{reflect}</svg>')
flat = open("layer-cone.svg").read().replace("</svg>", "")
print("ok")
