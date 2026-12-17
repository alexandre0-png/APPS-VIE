# Régénère src/ReplicatedStorage/Config/UIAssets.luau depuis assets/ui/ids.json et les tailles réelles des PNG (rendus Blender 64 px/unité).
import json, os
from PIL import Image
A = os.path.join(os.path.dirname(__file__), ".."); U = os.path.join(A, "ui"); ids = json.load(open(os.path.join(U, "ids.json")))
PX = 64
# nom -> (rayon d'angle en unités, hauteur de neige en unités, profondeur d'arête en unités) ; None = pas de 9-slice
SL = {"panel_ice": (1.0, .9, .5), "panel_frost": (1.0, .9, .5), "panel_dark": (.95, 0, .4), "toast": (.75, .44, .3), "title_bar": (1.1, .9, .4), "input": (.8, 0, .25),
      "tab_off": (.6, .25, .25), "tab_on": (.6, .3, .25), "bar_track": (.7, 0, .2), "bar_fill": (.7, 0, .2), "bar_fill_gold": (.7, 0, .2), "bar_fill_red": (.7, 0, .2)}
for t in ("ice", "gold", "red"):
    SL[f"button_{t}"] = (.8, .47, .4); SL[f"button_{t}_hover"] = (.8, .47, .4); SL[f"button_{t}_press"] = (.8, .4, .14)
PAD = {"round": .45, "round_hover": .45, "round_press": .4}
L = ["--!strict", "-- Config/UIAssets : kit d'interface « Hiver » (glace et neige rendues sous Blender Cycles, 64 px par unité, Approved). Sources : assets/ui, assets/src/ui_render.py (rendu),",
     "-- gen_ui_kit.py (toggles, curseur), gen_ui_config.py (ce fichier). Chaque entrée : id, size = {largeur, hauteur} en pixels de l'image, slice = marges 9-slice en pixels {l, t, r, b}",
     "-- (SliceCenter = Rect.new(l, t, W - r, H - b), ScaleType = Slice, SliceScale 0.5 pour des bords de ~2x moins épais que l'image), padTop = pixels de neige au-dessus du corps,",
     "-- pressedOffset = enfoncement (pixels image) du contenu d'un bouton pressé. Icônes : teintables par ImageColor3.", "local UIAssets = {", "\tImages = {"]
for n in sorted(ids):
    im = Image.open(os.path.join(U, n + ".png")); W, H = im.size
    e = f"\t\t{n} = {{ id = {ids[n]['id']}, size = {{ {W}, {H} }}"
    if n in SL:
        r, cap, dep = SL[n]; pad = round(cap * PX); lr = round(r * PX * 1.1); t = pad + round(r * PX * 0.95); b = round(r * PX * 0.95 + dep * PX * 0.35)
        if n.startswith('bar_'): lr = 50; t = b = H // 2 - 4
        e += f", slice = {{ l = {lr}, t = {t}, r = {lr}, b = {b} }}, padTop = {pad}"
        if n.endswith("_press"): e += f", pressedOffset = {round(dep * PX * 0.6)}"
    elif n in PAD: e += f", padTop = {round(PAD[n] * PX)}"
    L.append(e + " },")
L += ["\t},", "\t-- Polices Roblox (Font.fromName) : titres arrondis épais, texte courant lisible.", "\tFonts = { title = \"FredokaOne\", body = \"BuilderSans\", number = \"FredokaOne\" },",
      "\tPalette = {", "\t\ttext = { 250, 253, 255 }, textOutline = { 14, 38, 84 }, textDark = { 30, 70, 130 },", "\t\ticeTop = { 120, 196, 248 }, iceBottom = { 46, 122, 205 }, navy = { 14, 38, 84 },",
      "\t\tgold = { 255, 214, 80 }, danger = { 214, 62, 72 }, success = { 70, 200, 130 },", "\t},", "}", "", "return UIAssets", ""]
open(os.path.join(A, "..", "src", "ReplicatedStorage", "Config", "UIAssets.luau"), "w").write("\n".join(L))
print(len(ids), "images")
