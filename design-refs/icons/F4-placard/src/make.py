"""F4 展签 (freestyle). The app's own layout as an icon: the edge of a painting on a grey wall (石灰), and beside it the
museum label — serif title bar, a hairline, two mono lines, one vermilion dot (the app's 展签 in the right pane)."""
import sys; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import box as B
painting = B(-40, 196, 470, 800)                 # runs off the left edge: we only see its right part
glaze = B(-40, 150, 470, 560)                    # upper zone of the painting (sky), lower zone = water
card = B(560, 548, 892, 806)
title = B(604, 596, 800, 634)
rule = B(604, 664, 848, 670)
mono1 = B(604, 700, 760, 716); mono2 = B(604, 740, 714, 756)
dot = disc(836, 615, 19)
L = dict(sky="#56757A", water="#34494E", card="#FFFFFF", ink="#171717", rule="#D8D8D6", mono="#8A8A8A", dot="#A8371F")
# the painting: Vermeer's dark ground reduced to one thing — the pearl (珍珠 theme), nothing else
write("layer-painting.svg", f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs><radialGradient id="g" cx="0.55" cy="0.4" r="0.85"><stop offset="0" stop-color="#3B3127"/><stop offset="1" stop-color="#14110E"/></radialGradient><radialGradient id="p" cx="0.38" cy="0.34" r="0.7"><stop offset="0" stop-color="#FFFFFF"/><stop offset="0.55" stop-color="#D9D6CF"/><stop offset="1" stop-color="#8E8A82"/></radialGradient></defs><path fill="url(#g)" d="{to_d(painting)}"/><circle cx="232" cy="436" r="40" fill="url(#p)"/></svg>')
write("layer-card.svg", svg([(card, L["card"])]))
write("layer-text.svg", svg([(title, L["ink"]), (rule, L["rule"]), (mono1, L["mono"]), (mono2, L["mono"])]))
write("layer-dot.svg", svg([(dot, L["dot"])]))
print("ok")
