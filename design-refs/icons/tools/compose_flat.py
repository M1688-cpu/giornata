"""compose_flat.py SET_DIR: stack the spec's layer SVGs (back to front) on the light bg, clipped to a squircle -> SET_DIR/flat.svg"""
import json, os, re, sys
d = sys.argv[1]; src = os.path.join(d, "src"); spec = json.load(open(os.path.join(src, "spec.json")))
parts = []
for gi, g in enumerate(reversed(spec["groups"])):
    for li, l in enumerate(reversed(g["layers"])):
        t = open(os.path.join(src, l["file"])).read()
        inner = re.sub(r"^.*?<svg[^>]*>", "", t, flags=re.S).rsplit("</svg>", 1)[0]
        p = f"g{gi}l{li}"
        inner = re.sub(r'id="([^"]+)"', lambda m: f'id="{p}{m.group(1)}"', inner)
        inner = re.sub(r'url\(#([^)]+)\)', lambda m: f'url(#{p}{m.group(1)})', inner)
        op = l.get("opacity", 1)
        parts.append(f'<g opacity="{op}">{inner}</g>')
svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><title>Giornata icon</title><defs><clipPath id="sq"><rect width="1024" height="1024" rx="230"/></clipPath></defs>'
       f'<g clip-path="url(#sq)"><rect width="1024" height="1024" fill="{spec["bg"]}"/>{"".join(parts)}</g></svg>')
open(os.path.join(d, "flat.svg"), "w").write(svg)
print("wrote", os.path.join(d, "flat.svg"))
