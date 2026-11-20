"""build_icon.py SET_DIR  — reads SET_DIR/src/spec.json, builds SET_DIR/<bundle>.icon with icon-composer,
renders macOS previews with ictool, writes SET_DIR/AppIcon.appiconset and a preview strip.
spec: {"bundle": "Giornata", "bg": "#hex", "bg_dark": "#hex", "groups": [  # first = front-most
        {"name": str, "specular": bool, "shadow": "neutral|layer-color|none", "shadow_opacity": float,
         "translucency": float|null, "layers": [{"file": "x.svg", "name": str, "glass": bool, "dark": "#hex", "opacity": float}]}]}"""
import json, os, shutil, subprocess, sys
from PIL import Image
TOOLS = os.path.dirname(os.path.abspath(__file__))
IC = os.path.join(TOOLS, "icm/node_modules/.bin/icon-composer")
ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
def run(*a):
    r = subprocess.run([str(x) for x in a], capture_output=True, text=True)
    if r.returncode: sys.exit(f"FAILED {' '.join(map(str, a))}\n{r.stdout}\n{r.stderr}")
    return r.stdout
d = os.path.abspath(sys.argv[1]); src = os.path.join(d, "src")
spec = json.load(open(os.path.join(src, "spec.json")))
bundle = os.path.join(d, spec["bundle"] + ".icon")
shutil.rmtree(bundle, ignore_errors=True)
for gi, g in enumerate(spec["groups"]):
    for li, l in enumerate(g["layers"]):
        f = os.path.join(src, l["file"])
        if gi == 0 and li == 0:
            run(IC, "create", f, d, "--bundle-name", spec["bundle"], "--bg-color", spec["bg"], "--dark-bg-color", spec["bg_dark"],
                "--glyph-scale", 1, "--no-split-layers")
            # create names the first layer "glyph"; keep it, rename in manifest below
        else:
            a = [IC, "add-layer", bundle, f, "--name", l.get("name", l["file"][:-4]), "--group-index", gi]
            if li == 0: a.append("--create-group")
            if not l.get("glass", True): a.append("--no-glass")
            if "opacity" in l: a += ["--opacity", l["opacity"]]
            run(*a)
# manifest edits that the CLI does not cover (layer names, glass flag on the first layer, group names)
mf = os.path.join(bundle, "icon.json"); m = json.load(open(mf))
for gi, g in enumerate(spec["groups"]):
    m["groups"][gi]["name"] = g["name"]
    m["groups"][gi]["layers"][0]["name"] = g["layers"][0].get("name", g["layers"][0]["file"][:-4])
    m["groups"][gi]["layers"][0]["glass"] = g["layers"][0].get("glass", True)
json.dump(m, open(mf, "w"), indent=2)
for gi, g in enumerate(spec["groups"]):
    a = [IC, "glass", bundle, "--group-index", gi, "--specular" if g.get("specular", True) else "--no-specular",
         "--shadow-kind", g.get("shadow", "neutral"), "--shadow-opacity", g.get("shadow_opacity", 0.5)]
    if g.get("translucency") is not None: a += ["--translucency-enabled", "--translucency-value", g["translucency"]]
    else: a.append("--no-translucency-enabled")
    run(*a)
    for li, l in enumerate(g["layers"]):
        if l.get("dark"):
            run(IC, "appearance", bundle, "--target", "layer", "--appearance", "dark", "--group-index", gi, "--layer-index", li, "--fill-color", l["dark"])
        if l.get("tinted"):
            run(IC, "appearance", bundle, "--target", "layer", "--appearance", "tinted", "--group-index", gi, "--layer-index", li, "--fill-color", l["tinted"])
pv = os.path.join(d, "preview"); shutil.rmtree(pv, ignore_errors=True); os.makedirs(pv)
names = {"Default": "light", "Dark": "dark", "TintedLight": "tinted-light", "TintedDark": "tinted-dark", "ClearLight": "clear-light", "ClearDark": "clear-dark"}
for r, n in names.items():
    run(ICTOOL, bundle, "--export-image", "--output-file", os.path.join(pv, n + ".png"), "--platform", "macOS", "--rendition", r,
        "--width", 1024, "--height", 1024, "--scale", 1)
# legacy appiconset (macOS < 26): light render scaled into the 824 pt body of Apple's 1024 template
ai = os.path.join(d, "AppIcon.appiconset"); shutil.rmtree(ai, ignore_errors=True); os.makedirs(ai)
light = Image.open(os.path.join(pv, "light.png")).convert("RGBA")
base = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0)); body = light.resize((824, 824), Image.LANCZOS); base.paste(body, (100, 100), body)
imgs = []
for pt in (16, 32, 128, 256, 512):
    for sc in (1, 2):
        px = pt * sc; fn = f"icon_{px}.png"
        if not os.path.exists(os.path.join(ai, fn)): base.resize((px, px), Image.LANCZOS).save(os.path.join(ai, fn))
        imgs.append({"size": f"{pt}x{pt}", "idiom": "mac", "filename": fn, "scale": f"{sc}x"})
json.dump({"images": imgs, "info": {"version": 1, "author": "xcode"}}, open(os.path.join(ai, "Contents.json"), "w"), indent=2)
run(os.path.join(TOOLS, "venv/bin/python"), os.path.join(TOOLS, "montage.py"), os.path.join(pv, "strip.png"),
    *[os.path.join(pv, n + ".png") for n in ("light", "dark", "tinted-light", "tinted-dark", "clear-light")], "--cell", 260,
    "--labels", "light,dark,tinted light,tinted dark,clear")
print("built", bundle)
