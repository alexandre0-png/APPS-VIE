#!/usr/bin/env python3
"""Rendus Cycles de l'équipement (assets/fbx_equip) : chaque objet, puis un skieur R15 (ou un snowboardeur) vu de derrière, dans une pose du jeu.
Usage : <python avec bpy> assets/src/apercu_equipement.py [objets|skieur|planche] [avant]   -> assets/apercu/equipement/*.png (livrés en .jpg)
Rendu Blender hors moteur : ce n'est PAS une capture Roblox. Matériaux approchés de Shared/DecorMaterials (textures Ski_*, réflectance).
Les faces vues de dos sont MAGENTA : Roblox ne les affiche pas (contrôle de l'orientation des normales).
"""
import json, math, os, sys
import bpy
import numpy as np
from mathutils import Matrix, Vector as V

ICI = os.path.dirname(os.path.abspath(__file__)); A = os.path.join(ICI, "..")
sys.dont_write_bytecode = True; sys.path[:0] = [ICI, os.path.join(A, "animations")]
import make_equipement as M, r15
OUT = os.path.join(A, "apercu", "equipement"); TEX = os.path.join(A, "textures_pbr", "gen")
if not os.path.isdir(TEX): TEX = os.path.join(A, "textures_pbr")
MAT = {"Coque": (0.22, 0, "peinture"), "Noir": (0.42, 0, "peinture"), "Motif": (0.25, 0, "peinture"), "Carre": (0.28, 1, "acier"), "Gomme": (0.75, 0, "caoutchouc_pbr"), "Sangle": (0.85, 0, None), "Ecran": (0.03, 1, None)}
lin = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
rgb = lambda h: tuple(lin(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1,)
CMAT = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Roblox (x, y, z) -> Blender (-x, z, y), l'inverse de l'import


def matiere(cle, hexc):
    n = f"{cle}{hexc}"
    if n in bpy.data.materials: return bpy.data.materials[n]
    r, me, tex = MAT.get(cle, (0.7, 0, None)); m = bpy.data.materials.new(n); m.use_nodes = True; nt = m.node_tree; p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = rgb(hexc); p.inputs["Roughness"].default_value = r; p.inputs["Metallic"].default_value = me
    if cle == "Coque": p.inputs["Coat Weight"].default_value = 0.6; p.inputs["Coat Roughness"].default_value = 0.06
    f = tex and os.path.join(TEX, tex + "_normal.png")
    if f and os.path.exists(f):
        i = nt.nodes.new("ShaderNodeTexImage"); i.image = bpy.data.images.load(f, check_existing=True); i.image.colorspace_settings.name = "Non-Color"; i.projection = "BOX"; i.projection_blend = 0.3
        c = nt.nodes.new("ShaderNodeTexCoord"); s = nt.nodes.new("ShaderNodeMapping"); s.inputs["Scale"].default_value = (0.33,) * 3; nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = 0.35
        nt.links.new(c.outputs["Object"], s.inputs[0]); nt.links.new(s.outputs[0], i.inputs[0]); nt.links.new(i.outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], p.inputs["Normal"])
    g = nt.nodes.new("ShaderNodeNewGeometry"); e = nt.nodes.new("ShaderNodeEmission"); e.inputs[0].default_value = (1, 0, 1, 1); mx = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(g.outputs["Backfacing"], mx.inputs[0]); nt.links.new(p.outputs[0], mx.inputs[1]); nt.links.new(e.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], nt.nodes["Material Output"].inputs[0])
    return m


def scene(res=(900, 640), ech=40, sol=0.0):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = ech; sc.cycles.use_denoising = True
    sc.render.threads_mode = "FIXED"; sc.render.threads = 2; sc.render.resolution_x, sc.render.resolution_y = res; sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; g = nt.nodes.new("ShaderNodeTexGradient"); g.gradient_type = "EASING"; c = nt.nodes.new("ShaderNodeTexCoord"); mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, math.radians(90), 0); mp.inputs["Location"].default_value = (0.35, 0, 0); r = nt.nodes.new("ShaderNodeValToRGB"); r.color_ramp.elements[0].color = (0.75, 0.80, 0.88, 1); r.color_ramp.elements[1].color = (0.10, 0.27, 0.62, 1)
    nt.links.new(c.outputs["Generated"], mp.inputs[0]); nt.links.new(mp.outputs[0], g.inputs[0]); nt.links.new(g.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], nt.nodes["Background"].inputs[0]); nt.nodes["Background"].inputs[1].default_value = 0.8
    s = bpy.data.lights.new("s", "SUN"); s.energy = 4.5; s.angle = 0.02; so = bpy.data.objects.new("s", s); sc.collection.objects.link(so); so.rotation_euler = (math.radians(50), 0, math.radians(35))
    bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, sol)); p = bpy.context.active_object; m = bpy.data.materials.new("neige"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.82, 0.86, 0.92, 1); b.inputs["Roughness"].default_value = 0.6; nz = m.node_tree.nodes.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 60; bp = m.node_tree.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = 0.25
    m.node_tree.links.new(nz.outputs[0], bp.inputs["Height"]); m.node_tree.links.new(bp.outputs[0], b.inputs["Normal"]); p.data.materials.append(m)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; return sc


def cadre(sc, oeil, vise, f=50):
    c = sc.camera; c.data.lens = f; c.location = oeil; c.rotation_euler = (V(vise) - V(oeil)).to_track_quat("-Z", "Y").to_euler()


def pose(nom, m=None, teinte=None, avant=False):
    objs = M.construit(nom, vide=False); MAT["Tissu"] = (0.9, 0, None)
    for o in objs:
        cle, hx = o["cle"].split("__"); hx = teinte if teinte and cle == "Coque" else hx; o.data.materials.clear(); o.data.materials.append(matiere("Tissu" if cle == "Coque" and nom in ("Equip_Sac", "Equip_Cou") else cle, hx))
        if m is not None: o.matrix_world = m
    return objs


def rendre(sc, nom): sc.render.filepath = os.path.join(OUT, nom + ".png"); bpy.ops.render.render(write_still=True); print("->", nom, flush=True)


def objets(noms):
    VUES = {"Equip_Ski": [((-3.2, -4.6, 2.2), (0, -0.4, 0.1), 45), ((-1.5, 2.7, 1.3), (0, 0.5, 0.15), 50)], "Equip_Snowboard": [((-3.6, -5.6, 3.6), (0, 0, 0.2), 42), ((1.6, 4.2, 2.0), (0.5, 0, 0.3), 45)], "Equip_Baton": [((-1.6, -3.4, 1.7), (0, 0, 1.25), 45), ((-0.9, -1.0, 2.6), (0, 0.05, 2.2), 45)],
            "Equip_Casque": [((-1.9, -2.6, 1.5), (0, 0, 0.6), 50), ((1.6, 2.9, 1.5), (0, 0, 0.6), 50)], "Equip_Masque": [((-1.4, -2.4, 0.9), (0, 0.4, 0.2), 50), ((1.2, 3.2, 1.6), (0, 0.5, 0.2), 50)],
            "Equip_Sac": [((-1.6, 2.9, 1.5), (0, 0, 0.7), 45), ((2.6, -1.9, 1.7), (0, 0, 0.7), 45)]}
    for nom in noms or M.OBJETS:
        for k, (e, v, f) in enumerate(VUES.get(nom, [((-1.7, -2.3, 1.5), (0, 0, 0.2), 50)])):
            sc = scene((640, 460), 14); ob = pose(nom); z = min(v2.co.z for o in ob for v2 in o.data.vertices); 
            for o in ob: o.location.z -= z
            cadre(sc, e, v, f); rendre(sc, nom + ("_dos" if k else ""))


def clip(nom, f):
    d = json.load(open(os.path.join(A, "animations", "export", nom + ".json"))); at = lambda t, k: t[k][max(i for i, x in enumerate(t["f"]) if x <= f)]
    return r15.fk({j: r15.qnorm(np.array(at(t, "q"))) for j, t in d["tracks"].items()}, at(d["root"], "p") if "root" in d else (0, 0, 0))


def monde(m4, dec=(0, 0, 0)):
    """matrice Blender d'un objet dont l'origine est à `dec` (repère Roblox) dans la pièce `m4`"""
    R = CMAT @ Matrix(m4[:3, :3].tolist()) @ CMAT.transposed(); p = CMAT @ V((m4 @ np.array([*dec, 1.0]))[:3]); return Matrix.Translation(p) @ R.to_4x4()


def pave(m4, dec, taille, hexc, ch=0.0, cle="Peau", r=0.75):
    MAT.setdefault(cle, (r, 0, None)); bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.active_object; o.scale = (taille[0], taille[2], taille[1]); bpy.ops.object.transform_apply(scale=True); o.matrix_world = monde(m4, dec); o.data.materials.append(matiere(cle, hexc))
    if ch: b = o.modifiers.new("b", "BEVEL"); b.width = ch; b.segments = 3; bpy.ops.object.shade_smooth()


def tete(m4, hexc):
    """tête du R15 actuel : cylindre arrondi de 1,16 de diamètre et 1,18 de haut"""
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.58, depth=1.18); o = bpy.context.active_object; o.matrix_world = monde(m4); MAT["Peau"] = (0.7, 0, None); o.data.materials.append(matiere("Peau", hexc))
    b = o.modifiers.new("b", "BEVEL"); b.width = 0.2; b.segments = 5; b.limit_method = "ANGLE"; bpy.ops.object.shade_smooth()


def skieur(nom, planche=False, avant=False):
    sc = scene((900, 720), 20, sol=-3.12 if not planche else -3.0); P = clip("board_skid" if planche else "ski_glide", 10); T = {"veste": "506FA6", "casque": "A564E1", "ski": "5096E6", "masque": "EEC048", "baton": "A564E1", "sac": "6EBE78"}
    for p, t in r15.SIZES.items():
        if p == "HumanoidRootPart": continue
        c = "D9A98A" if p == "Head" else "26282E" if "Hand" in p or "Foot" in p else T["veste"] if "Arm" in p or "Torso" in p else "2C313C"
        if p == "Head":  # tête du R15 actuel : cylindre arrondi de 1,16 de diamètre et 1,18 de haut
            tete(P[p], c); continue
        pave(P[p], (0, 0, 0), t, c, 0.09)
    hrp = P["HumanoidRootPart"]
    if avant:
        S = lambda m, d, t, c: pave(m, d, t, c, 0, "Plastique", 0.35)
        if planche: S(hrp, (0, -2.91, 0), (6.4, 0.18, 1.9), T["ski"])
        else:
            for f in ("LeftFoot", "RightFoot"): S(P[f], (0, -0.21, -0.4), (0.5, 0.12, 6.2), T["ski"])
            for h in ("LeftHand", "RightHand"): S(P[h], (0, -0.5, 0), (0.15, 3.2, 0.15), T["baton"])
        S(P["Head"], (0, 0.55, 0), (1.3, 0.55, 1.3), T["casque"]); S(P["Head"], (0, 0.05, -0.62), (1.25, 0.3, 0.2), T["masque"]); S(P["UpperTorso"], (0, 0.1, 0.75), (1.2, 1.4, 0.6), T["sac"])
    else:
        if planche: pose("Equip_Snowboard", monde(hrp, (0, -3.0, 0)), T["ski"])
        else:
            for f in ("LeftFoot", "RightFoot"): pose("Equip_Ski", monde(P[f], (0, -0.27, -0.4)), T["ski"])
            for h in ("LeftHand", "RightHand"): pose("Equip_Baton", monde(P[h], (0, -2.1, 0)), T["baton"])
        pose("Equip_Casque", monde(P["Head"]), T["casque"]); pose("Equip_Masque", monde(P["Head"], (0, 0.05, -0.62)), T["masque"]); pose("Equip_Sac", monde(P["UpperTorso"], (0, 0.1, 0.75)), T["sac"])
    cadre(sc, (3.4, 8.2, 2.6), (0, -0.6, -1.0), 42); rendre(sc, nom)
    if not avant: cadre(sc, (-4.6, -7.4, 1.4), (0, -0.6, -1.1), 42); rendre(sc, nom + "_face")


def personnage(d, T):
    """personnage R15 équipé dans une pose exportée du jeu ; retourne ses objets (origine : HumanoidRootPart, repère Blender)"""
    avant = set(bpy.data.objects); P = {k: r15.mat4(np.array(v["r"]).reshape(3, 3), v["p"]) for k, v in d["parts"].items()}; hrp = np.eye(4)
    for p, t in r15.SIZES.items():
        if p == "HumanoidRootPart": continue
        c = "D9A98A" if p == "Head" else "26282E" if "Hand" in p or "Foot" in p else T["veste"] if "Arm" in p or "Torso" in p else "2C313C"
        if p == "Head": tete(P[p], c)
        else: pave(P[p], (0, 0, 0), t, c, 0.09)
    if d["board"]: pose("Equip_Snowboard", monde(hrp, (0, -3.0, 0)), T["ski"])
    else:
        for f in ("LeftFoot", "RightFoot"): pose("Equip_Ski", monde(P[f], (0, -0.27, -0.4)), T["ski"])
        for b in d["poles"]:
            h = -np.array(b["dir"]); x = np.array([1.0, 0, 0]); x = x - h * h[0]; x /= np.linalg.norm(x); R = np.stack([x, h, np.cross(x, h)], 1)
            pose("Equip_Baton", monde(r15.mat4(R, np.array(b["at"]) - h * 2.1)), T["baton"])
    pose("Equip_Casque", monde(P["Head"]), T["casque"]); pose("Equip_Masque", monde(P["Head"], (0, 0.05, -0.62)), T["masque"]); pose("Equip_Sac", monde(P["UpperTorso"], (0, 0.1, 0.75)), T["sac"])
    return [o for o in bpy.data.objects if o not in avant]


def poses(fichier):
    """poses réelles du jeu (lune run tools/poses_equipement.luau -- <fichier>) : de dos et de face -> poses_<nom>.png, poses_<nom>_face.png"""
    T = {"veste": "506FA6", "casque": "A564E1", "ski": "5096E6", "masque": "EEC048", "baton": "A564E1", "sac": "6EBE78"}
    for d in json.load(open(fichier)):
        sc = scene((460, 420), 10, sol=-3.0 if d["board"] else -3.12); personnage(d, T)
        # descente : -Z de la racine à ski (Blender -Y), -X de la racine en planche (Blender +X)
        cam = (lambda v: (-v[1], v[0], v[2])) if d["board"] else (lambda v: v)
        cadre(sc, cam((3.0, 8.4, 2.4)), (0, 0, -1.0), 36); rendre(sc, "poses_" + d["name"]); cadre(sc, cam((-4.4, -7.8, 1.2)), (0, 0, -1.0), 36); rendre(sc, "poses_" + d["name"] + "_face")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); a = sys.argv[1:]
    if a and a[0] == "poses": poses(a[1]); sys.exit()
    if a and a[0] == "skieur": skieur("skieur_avant" if "avant" in a else "skieur", avant="avant" in a)
    elif a and a[0] == "planche": skieur("snowboardeur", planche=True)
    else: objets([x for x in a if x.startswith("Equip_")])
