#!/usr/bin/env python3
"""Planches « avant / après » des modèles du jeu, rendues sous Blender (Cycles CPU), hors moteur : ce n'est PAS une capture Studio.

Pour chaque modèle : import du FBX (1 unité = 1 stud, Z en haut, devant = -Y), deux rendus au même cadrage et à la même lumière
(soleil alpin bas + ciel bleu, sol de neige) :
  AVANT : chaque pièce en aplat de la couleur `RRGGBB` de son nom, plastique mat (ce que montrait le jeu) ; fenêtres orange.
  APRÈS : aspect donné par le VRAI `Shared/DecorMaterials.resolve` (appelé sous Lune, rien n'est réécrit ici) et par
          `Config/Materials.Variants` (texture, `tile` = studs par tuile). Texture projetée en boîte (triplanaire, coordonnées de
          l'objet, aucune UV), albédo x couleur de la pièce, normale (OpenGL) et rugosité branchées, carte de métal pour les variantes
          `metal`. `Glass` : verre sombre réfléchissant, ou transparent si l'aspect porte une transparence. `Snow` : texture
          `poudreuse`, tuile 16, teinte (236, 241, 248). Matériau sans variante (Fabric) : aplat rugueux. Pièce non résolue : aplat.

Nom de pièce passé aux règles : `Clé__RRGGBB` (les deux premiers segments du nom d'objet du FBX ; les FBX portent un troisième
segment `__bois`, `__metal`... qui n'est pas transmis ici).

Hypothèses du rendu, NON vérifiées dans le moteur : orientation de la projection (rangs horizontaux sur les faces verticales,
U = X et V = Y sur les faces horizontales), mélange entre faces, produit albédo x teinte en espace linéaire.

Dépendances : Python avec bpy (Blender en module), numpy, Pillow ; `lune` dans le PATH ou dans ~/.roblox-tools/bin.
Usage (chemins relatifs au dépôt, le répertoire courant n'importe pas) :
    <python-avec-bpy> assets/src/apercu_realisme.py [--samples 48] [--planche batiments|remontees_arbres] [--garder DOSSIER]
Sorties : assets/apercu/realisme/batiments.jpg et assets/apercu/realisme/remontees_arbres.jpg
"""
import argparse
import json
import math
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import bpy
from mathutils import Vector
from PIL import Image, ImageDraw, ImageFont

JEU = Path(__file__).resolve().parents[2]  # jeu-ski/
TEX = JEU / "assets" / "textures_pbr" / "gen"
OUT = JEU / "assets" / "apercu" / "realisme"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
FONT_B = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
BANDEAU = "Rendu Blender hors moteur : ce n'est pas une capture Roblox Studio"
SNOW_TINT = (236, 241, 248)  # Config/Terrain : couleur de la neige (Snow)
SNOW_TEX, SNOW_TILE = "poudreuse", 16.0
BUDGET = 780_000  # octets par planche (deux planches <= 1,6 Mo)

# Planches : (fichier, titre, [modèle, libellé, hauteur de ligne px, vues]) ; vue = (largeur px, z bas, z haut) en fraction de la hauteur.
PLANCHES = {
    "batiments": (
        "Bâtiments : aplats d'origine / matériaux PBR par règle de nom",
        [
            ("Chalet_A", "Chalet en rondins", 600, [(960, 0.0, 1.0)]),
            ("Hotel_A", "Hôtel", 600, [(960, 0.0, 1.0)]),
            ("Gondola_StationBottom", "Gare de télécabine (aval)", 600, [(960, 0.0, 1.0)]),
        ],
    ),
    "remontees_arbres": (
        "Remontées, arbres, rochers : aplats d'origine / matériaux PBR par règle de nom",
        [
            ("Pylon_Lift_A", "Pylône (vue entière + tête)", 620, [(300, 0.0, 1.0), (656, 0.74, 1.0)]),
            ("Gondola_Cabin", "Cabine", 520, [(960, 0.0, 1.0)]),
            ("Tree_Spruce_D", "Épicéa (vue entière + bas du houppier)", 640, [(420, 0.0, 1.0), (536, 0.0, 0.38)]),
            ("Rocher_A", "Rocher", 440, [(960, 0.0, 1.0)]),
        ],
    ),
}

# ---------------------------------------------------------------------------------------------------------------- règles (Lune)

LUNE_SCRIPT = """-- Script jetable écrit puis supprimé par assets/src/apercu_realisme.py : exporte l'aspect de chaque pièce en JSON.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local DecorMaterials = require("../src/ReplicatedStorage/Shared/DecorMaterials")
local Materials = require("../src/ReplicatedStorage/Config/Materials")
local input = serde.decode("json", fs.readFile(process.args[1]))
local looks = {}
for _, it in ipairs(input) do
	local look = DecorMaterials.resolve(it.model, it.part)
	table.insert(looks, { model = it.model, part = it.part, look = look })
end
fs.writeFile(process.args[2], serde.encode("json", { looks = looks, variants = Materials.Variants }))
"""


def resolve_all(pairs):
    """[(modèle, pièce)] -> ({(modèle, pièce): aspect ou None}, variantes) en appelant le vrai DecorMaterials.resolve sous Lune."""
    env = dict(os.environ)
    env["PATH"] = str(Path.home() / ".roblox-tools" / "bin") + os.pathsep + env.get("PATH", "")
    script = JEU / "tests" / "_apercu_realisme_tmp.luau"
    with tempfile.TemporaryDirectory() as tmp:
        fin, fout = Path(tmp) / "in.json", Path(tmp) / "out.json"
        fin.write_text(json.dumps([{"model": m, "part": p} for m, p in pairs]))
        script.write_text(LUNE_SCRIPT)
        try:
            r = subprocess.run(["lune", "run", str(script.relative_to(JEU)), str(fin), str(fout)], cwd=JEU, env=env, capture_output=True, text=True)
            if r.returncode != 0:
                sys.exit("lune a échoué :\n" + r.stdout + r.stderr)
            data = json.loads(fout.read_text())
        except FileNotFoundError:
            sys.exit("lune introuvable (scripts/setup-roblox-toolchain.sh l'installe dans ~/.roblox-tools/bin)")
        finally:
            script.unlink(missing_ok=True)
    return {(d["model"], d["part"]): d.get("look") for d in data["looks"]}, data["variants"]


def game_part_name(obj_name):
    """Nom de pièce `Clé__RRGGBB` : deux premiers segments du nom d'objet (sans le suffixe .001 de Blender)."""
    seg = obj_name.split(".")[0].split("__")
    return "__".join(seg[:2])


def name_color(part):
    seg = part.split("__")
    if len(seg) >= 2 and len(seg[1]) == 6:
        try:
            return tuple(int(seg[1][i : i + 2], 16) for i in (0, 2, 4))
        except ValueError:
            pass
    return (136, 136, 136)


# ---------------------------------------------------------------------------------------------------------------- matériaux Blender


def lin(c):
    """sRGB 0..255 -> linéaire 0..1 (RGBA)."""
    f = lambda v: (v / 255 / 12.92) if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4
    return (f(c[0]), f(c[1]), f(c[2]), 1.0)


_images = {}


def image(tex, kind):
    key = f"{tex}_{kind}"
    if key not in _images:
        img = bpy.data.images.load(str(TEX / f"{key}.png"))
        img.colorspace_settings.name = "sRGB" if kind == "albedo" else "Non-Color"
        _images[key] = img
    return _images[key]


def new_mat(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    return mat, nt, out


def principled(nt, color, rough, spec=0.5):
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = lin(color)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    return b


def mat_flat(color, rough=0.55, spec=0.35):
    """Aplat : plastique mat teinté (aspect d'origine du jeu, et repli des pièces non résolues)."""
    mat, nt, out = new_mat("aplat_%02X%02X%02X" % tuple(color))
    nt.links.new(principled(nt, color, rough, spec).outputs[0], out.inputs[0])
    return mat


def mat_glass(color, reflectance, transparency):
    """Verre Roblox approché : corps sombre lisse, part de reflet miroir = Reflectance, part transparente = Transparency."""
    mat, nt, out = new_mat("verre")
    body = principled(nt, color, 0.06, 0.8)
    gloss = nt.nodes.new("ShaderNodeBsdfGlossy")
    gloss.inputs["Roughness"].default_value = 0.03
    mix = nt.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = reflectance or 0.0
    nt.links.new(body.outputs[0], mix.inputs[1])
    nt.links.new(gloss.outputs[0], mix.inputs[2])
    last = mix
    if transparency:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix2 = nt.nodes.new("ShaderNodeMixShader")
        mix2.inputs[0].default_value = transparency
        nt.links.new(mix.outputs[0], mix2.inputs[1])
        nt.links.new(tr.outputs[0], mix2.inputs[2])
        last = mix2
    nt.links.new(last.outputs[0], out.inputs[0])
    return mat


def mat_pbr(tex, tile, color, metal=False, sharp=8.0, normal_strength=1.0):
    """Projection en boîte de la texture `tex` (1 tuile = `tile` studs), en coordonnées de l'objet, sans UV.
    Faces ±X : (u, v) = (y, z) ; faces ±Y : (x, z) ; faces ±Z : (x, y). Poids = |normale|^sharp normalisés.
    Normale : la pente (tx, ty) de la carte tangente est ajoutée à la normale géométrique selon les axes (u, v) de chaque face."""
    mat, nt, out = new_mat(f"pbr_{tex}_{tile:g}_%02X%02X%02X" % tuple(color))
    N, L = nt.nodes.new, nt.links.new

    def math_(op, a, b=None):
        n = N("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L(v, n.inputs[i])
        return n.outputs[0]

    def vmath(op, a, b=None, c=None, scale=None):
        n = N("ShaderNodeVectorMath")
        n.operation = op
        for i, v in enumerate((a, b, c)):
            if v is None:
                continue
            if isinstance(v, tuple):
                n.inputs[i].default_value = v
            else:
                L(v, n.inputs[i])
        if scale is not None:
            if isinstance(scale, (int, float)):
                n.inputs["Scale"].default_value = scale
            else:
                L(scale, n.inputs["Scale"])
        return n.outputs[0]

    def comb(x, y, z):
        n = N("ShaderNodeCombineXYZ")
        for i, v in enumerate((x, y, z)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L(v, n.inputs[i])
        return n.outputs[0]

    tc = N("ShaderNodeTexCoord")
    geo = N("ShaderNodeNewGeometry")
    pos = N("ShaderNodeSeparateXYZ")
    L(vmath("SCALE", tc.outputs["Object"], scale=1.0 / tile), pos.inputs[0])
    px, py, pz = pos.outputs
    uvs = [comb(py, pz, 0.0), comb(px, pz, 0.0), comb(px, py, 0.0)]
    nrm = N("ShaderNodeSeparateXYZ")
    L(vmath("ABSOLUTE", geo.outputs["Normal"]), nrm.inputs[0])
    w = [math_("POWER", o, sharp) for o in nrm.outputs]
    total = math_("ADD", math_("ADD", w[0], w[1]), w[2])
    w = [math_("DIVIDE", x, total) for x in w]

    def sample(kind):
        outs = []
        for uv in uvs:
            t = N("ShaderNodeTexImage")
            t.image = image(tex, kind)
            L(uv, t.inputs["Vector"])
            outs.append(t.outputs["Color"])
        return outs

    def blend(cols):
        acc = vmath("SCALE", cols[0], scale=w[0])
        for c, wi in zip(cols[1:], w[1:]):
            acc = vmath("ADD", acc, vmath("SCALE", c, scale=wi))
        return acc

    bsdf = N("ShaderNodeBsdfPrincipled")
    L(vmath("MULTIPLY", blend(sample("albedo")), lin(color)[:3]), bsdf.inputs["Base Color"])
    rough = N("ShaderNodeSeparateXYZ")
    L(blend(sample("roughness")), rough.inputs[0])
    L(rough.outputs[0], bsdf.inputs["Roughness"])
    if metal:
        met = N("ShaderNodeSeparateXYZ")
        L(blend(sample("metalness")), met.inputs[0])
        L(met.outputs[0], bsdf.inputs["Metallic"])
    acc = geo.outputs["Normal"]
    for axis, col in enumerate(sample("normal")):
        t = N("ShaderNodeSeparateXYZ")
        L(vmath("MULTIPLY_ADD", col, (2.0, 2.0, 2.0), (-1.0, -1.0, -1.0)), t.inputs[0])
        tx, ty = t.outputs[0], t.outputs[1]
        off = (comb(0.0, tx, ty), comb(tx, 0.0, ty), comb(tx, ty, 0.0))[axis]
        acc = vmath("ADD", acc, vmath("SCALE", off, scale=math_("MULTIPLY", w[axis], normal_strength)))
    L(vmath("NORMALIZE", acc), bsdf.inputs["Normal"])
    L(bsdf.outputs[0], out.inputs[0])
    return mat


_cache = {}


def cached(key, make):
    if key not in _cache:
        _cache[key] = make()
    return _cache[key]


def mat_after(look, color, variants):
    """Matériau Blender d'un aspect résolu (dict JSON de DecorMaterials.resolve) pour une pièce de couleur `color`."""
    if look is None:
        return cached(("flat", color), lambda: mat_flat(color))
    col = tuple(look["color"]) if look.get("color") else color
    m = look["material"]
    if m == "Glass":
        return cached(("glass", col, look.get("reflectance"), look.get("transparency")), lambda: mat_glass(col, look.get("reflectance"), look.get("transparency")))
    if m == "Snow":  # pas de variante : l'override du matériau de base donne Ski_Poudreuse, teinte de la neige du terrain
        return cached(("snow",), lambda: mat_pbr(SNOW_TEX, SNOW_TILE, SNOW_TINT))
    v = variants.get(look.get("variant") or "")
    if v is None:  # matériau de base de Roblox sans variante (Fabric) : sa texture n'existe pas hors moteur
        return cached(("base", m, col), lambda: mat_flat(col, 0.9, 0.2))
    return cached((v["texture"], v["tile"], col), lambda: mat_pbr(v["texture"], float(v["tile"]), col, bool(v.get("metal"))))


# ---------------------------------------------------------------------------------------------------------------- scène et rendu


def fbx_path(model):
    for d in ("fbx_v2", "fbx"):
        p = JEU / "assets" / d / f"{model}.fbx"
        if p.exists():
            return p
    sys.exit(f"modèle introuvable : {model}")


def setup_scene(samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _images.clear()
    _cache.clear()
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    c = s.cycles
    c.device = "CPU"
    c.samples = samples
    c.use_adaptive_sampling = True
    c.adaptive_threshold = 0.02
    c.use_denoising = True
    try:
        c.denoiser = "OPENIMAGEDENOISE"
    except TypeError:
        c.use_denoising = False
    c.max_bounces, c.diffuse_bounces, c.glossy_bounces, c.transparent_max_bounces = 4, 2, 3, 8
    c.caustics_reflective = c.caustics_refractive = False
    s.render.threads_mode = "FIXED"
    s.render.threads = os.cpu_count() or 4
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.file_format = "PNG"
    # ciel : dégradé bleu, horizon clair
    w = bpy.data.worlds.new("ciel")
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    tc, sep, ramp = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ"), nt.nodes.new("ShaderNodeValToRGB")
    bg, out = nt.nodes.new("ShaderNodeBackground"), nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])  # direction de vue : z = hauteur sur l'horizon
    nt.links.new(sep.outputs[2], ramp.inputs[0])
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.0, (0.62, 0.78, 1.0, 1)
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.75, (0.16, 0.36, 0.85, 1)
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.5
    nt.links.new(bg.outputs[0], out.inputs[0])
    s.world = w
    # soleil alpin bas (28° au-dessus de l'horizon), venant de l'avant gauche : lumière rasante sur les façades
    sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 5.5, math.radians(1.2), (1.0, 0.93, 0.82)
    to_sun = Vector((-0.42, -0.80, 0.47)).normalized()
    sun.rotation_euler = to_sun.to_track_quat("Z", "Y").to_euler()
    s.collection.objects.link(sun)
    # sol de neige (identique dans les deux rendus)
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = "sol"
    ground.data.materials.append(mat_pbr(SNOW_TEX, SNOW_TILE, SNOW_TINT))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens, cam.data.clip_end = 70, 5000
    s.collection.objects.link(cam)
    s.camera = cam
    return s, cam, ground


def frame(scene, cam, coords, w, h, margin=1.07):
    """Cadre `coords` (points monde) dans une image w x h, vue de trois quarts avant gauche, légèrement plongeante."""
    scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = w, h, 100
    view = Vector((0.62, 1.0, -0.17)).normalized()  # direction de visée
    cam.rotation_euler = (-view).to_track_quat("Z", "Y").to_euler()
    bpy.context.view_layer.update()
    flat = [x for p in coords for x in p]
    loc, _ = cam.camera_fit_coords(bpy.context.evaluated_depsgraph_get(), flat)
    centre = sum(coords, Vector()) / len(coords)
    cam.location = centre + (Vector(loc) - centre) * margin
    bpy.context.view_layer.update()


def render_model(model, views, row_h, samples, tmp, log):
    """Rend AVANT et APRÈS pour chaque vue ; renvoie ([images avant], [images après], [(pièce, aspect)])."""
    scene, cam, ground = setup_scene(samples)
    before = set(scene.objects)
    bpy.ops.import_scene.fbx(filepath=str(fbx_path(model)))
    objs = [o for o in scene.objects if o not in before and o.type == "MESH"]
    for o in objs:
        o.data.materials.clear()
    parts = {o: game_part_name(o.name) for o in objs}
    looks, variants = resolve_all(sorted({(model, p) for p in parts.values()}))
    corners = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    zmin, zmax = min(c.z for c in corners), max(c.z for c in corners)
    ground.location.z = zmin
    imgs = {"avant": [], "apres": []}
    for phase in ("avant", "apres"):
        for o in objs:
            color = name_color(parts[o])
            m = cached(("flat", color), lambda: mat_flat(color)) if phase == "avant" else mat_after(looks[(model, parts[o])], color, variants)
            o.data.materials.clear()
            o.data.materials.append(m)
        for i, (w, lo, hi) in enumerate(views):
            zl, zh = zmin + (zmax - zmin) * lo, zmin + (zmax - zmin) * hi
            frame(scene, cam, [Vector((c.x, c.y, min(max(c.z, zl), zh))) for c in corners], w, row_h)
            path = str(Path(tmp) / f"{model}_{phase}_{i}.png")
            scene.render.filepath = path
            t0 = time.time()
            bpy.ops.render.render(write_still=True)
            log.append((model, phase, i, time.time() - t0))
            imgs[phase].append(Image.open(path).convert("RGB"))
    table = sorted({(p, json.dumps(looks[(model, p)], sort_keys=True) if looks[(model, p)] else "NON RÉSOLUE (aplat)") for p in parts.values()})
    return imgs["avant"], imgs["apres"], table, looks, variants


# ---------------------------------------------------------------------------------------------------------------- planche


def font(size, bold=False):
    return ImageFont.truetype(FONT_B if bold and os.path.exists(FONT_B) else FONT, size)


def join(images, gap=4, bg=(22, 24, 28)):
    w = sum(i.width for i in images) + gap * (len(images) - 1)
    out = Image.new("RGB", (w, images[0].height), bg)
    x = 0
    for i in images:
        out.paste(i, (x, 0))
        x += i.width + gap
    return out


def summary(looks, variants):
    names = []
    for look in looks.values():
        if look is None:
            n = "aplat (non résolue)"
        elif look.get("variant"):
            n = look["variant"].replace("Ski_", "")
        else:
            n = {"Snow": "Poudreuse (Snow)", "Glass": "verre", "Fabric": "Fabric (sans texture ici)"}.get(look["material"], look["material"])
        if n not in names:
            names.append(n)
    return ", ".join(sorted(names, key=str.lower))


def build_sheet(title, rows, path):
    M, GAP, HEAD, BAND, LAB = 14, 12, 46, 40, 34
    cw = max(r["avant"].width for r in rows)
    W = 2 * cw + GAP + 2 * M
    H = BAND + HEAD + sum(r["avant"].height + LAB for r in rows) + M
    sheet = Image.new("RGB", (W, H), (22, 24, 28))
    d = ImageDraw.Draw(sheet)
    d.rectangle([0, 0, W, BAND], fill=(196, 120, 20))
    d.text((W // 2, BAND // 2), BANDEAU, font=font(22, True), fill=(255, 255, 255), anchor="mm")
    y = BAND
    d.text((M, y + 6), title, font=font(17, True), fill=(235, 238, 242))
    d.text((M, y + 27), "AVANT : aplat de la couleur RRGGBB du nom de pièce, plastique mat", font=font(13), fill=(170, 176, 186))
    d.text((M + cw + GAP, y + 27), "APRÈS : DecorMaterials.resolve + Config/Materials, texture projetée en boîte (tile studs)", font=font(13), fill=(170, 176, 186))
    y += HEAD
    for r in rows:
        d.text((M, y + 8), r["label"], font=font(16, True), fill=(255, 255, 255))
        lw = d.textlength(r["label"], font=font(16, True))
        txt = "  " + r["detail"]
        f = font(13)
        while d.textlength(txt, font=f) > W - 2 * M - lw and len(txt) > 20:
            txt = txt[:-4] + "…"
        d.text((M + lw, y + 11), txt, font=f, fill=(170, 176, 186))
        y += LAB
        for k, (img, tag) in enumerate(((r["avant"], "AVANT"), (r["apres"], "APRÈS"))):
            x = M + k * (cw + GAP)
            sheet.paste(img, (x, y))
            tw = d.textlength(tag, font=font(15, True))
            d.rectangle([x + 8, y + 8, x + 22 + tw, y + 34], fill=(0, 0, 0))
            d.text((x + 15, y + 12), tag, font=font(15, True), fill=(255, 210, 120) if k == 0 else (150, 230, 170))
        y += r["avant"].height
    path.parent.mkdir(parents=True, exist_ok=True)
    q, scale = 82, 1.0
    while True:
        im = sheet if scale == 1.0 else sheet.resize((int(W * scale), int(H * scale)), Image.LANCZOS)
        im.save(path, "JPEG", quality=q, optimize=True, progressive=True, subsampling=2)
        if path.stat().st_size <= BUDGET or (q <= 66 and scale <= 0.7):
            break
        if q > 66:
            q -= 4
        else:
            scale -= 0.08
    return im.size, q, path.stat().st_size


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--samples", type=int, default=48, help="échantillons Cycles par pixel (débruitage OIDN ensuite)")
    ap.add_argument("--planche", choices=sorted(PLANCHES), action="append", help="ne rendre que cette planche")
    ap.add_argument("--garder", help="dossier où conserver les rendus PNG de chaque vue (sinon dossier temporaire)")
    a = ap.parse_args()
    t_all, log = time.time(), []
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = a.garder or tmpdir
        Path(tmp).mkdir(parents=True, exist_ok=True)
        for key in a.planche or list(PLANCHES):
            title, models = PLANCHES[key]
            rows = []
            for model, label, row_h, views in models:
                avant, apres, table, looks, variants = render_model(model, views, row_h, a.samples, tmp, log)
                src = fbx_path(model).parent.name
                rows.append({"label": f"{label} : {model}", "detail": f"(assets/{src})  après : {summary(looks, variants)}", "avant": join(avant), "apres": join(apres)})
                print(f"\n== {model} (assets/{src}/{model}.fbx)")
                for part, look in table:
                    print(f"   {part:28s} {look}")
            size, q, weight = build_sheet(title, rows, OUT / f"{key}.jpg")
            print(f"\n>> {OUT / (key + '.jpg')} : {size[0]}x{size[1]} px, qualité {q}, {weight / 1000:.0f} ko")
    print("\nTemps de rendu (s) :")
    for model, phase, i, dt in log:
        print(f"   {model:24s} {phase:6s} vue {i} : {dt:5.1f}")
    print(f"   total rendus {sum(x[3] for x in log):.0f} s, script entier {time.time() - t_all:.0f} s")


if __name__ == "__main__":
    main()
