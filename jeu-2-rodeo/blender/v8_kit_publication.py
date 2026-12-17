# Kit de rendu des visuels de publication (icone, miniatures) a partir des FBX approuves du jeu (art/out/).
# Aucun modele nouveau n'est exporte : les scenes sont composees pour l'image seulement. Couleurs lues dans le nom des
# objets (« Nom__RRGGBB », convention des kits v5/v7). Rendu Cycles (CPU) + debruitage, eclairage chaud de la planche cible.
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "art", "out")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MATS.clear()


def hex_lin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)


def rgb_lin(rgb):
    return hex_lin("%02X%02X%02X" % tuple(rgb))


_MATS = {}
DROP_PARTS = ("Tache", "Grain")


def mat(col, rough=0.62, emit=0.0):
    key = (tuple(round(x, 4) for x in col), rough, emit)
    if key in _MATS:
        return _MATS[key]
    m = bpy.data.materials.new("M%d" % len(_MATS))
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    if emit > 0:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = emit
    _MATS[key] = m
    return m


def name_hex(o):
    h = o.name.split("__")[-1].split(".")[0][:6]
    try:
        int(h, 16)
        return h.upper() if len(h) == 6 else None
    except ValueError:
        return None


def load(rel, loc=(0, 0, 0), rot=0.0, scale=1.0, recolor=None, tilt=(0.0, 0.0)):
    """Importe art/out/<rel>.fbx sous un Empty pose en loc, tourne de rot degres autour de Z (l'avant des animaux est -Y).
    recolor : fonction (hex) -> (r,g,b,a) lineaire ou None (garde la couleur)."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(OUT, rel + ".fbx"))
    new = [o for o in bpy.context.scene.objects if o not in before]
    # Decalques plats des habitats (taches d'herbe, grain du sol) : sous Cycles, leurs faces superposees au sol donnent
    # des taches noires (rendu de controle Workbench correct). On les retire de l'image : detail mineur.
    for o in list(new):
        if o.type == "MESH" and o.name.split("__")[0] in DROP_PARTS:
            new.remove(o)
            bpy.data.objects.remove(o)
    root = bpy.data.objects.new("R_" + os.path.basename(rel), None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.type == "MESH":
            h = name_hex(o)
            col = hex_lin(h) if h else (0.5, 0.5, 0.5, 1.0)
            if recolor and h:
                col = recolor(h) or col
            o.data.materials.clear()
            o.data.materials.append(mat(col))
        if o.parent is None:
            o.parent = root
    root.location = loc
    root.rotation_euler = (math.radians(tilt[0]), math.radians(tilt[1]), math.radians(rot))
    root.scale = (scale, scale, scale)
    return root


def box(loc, size, col, rot=0.0, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    o = bpy.context.active_object
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    o.rotation_euler = (0, 0, math.radians(rot))
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 2
    o.data.materials.append(mat(col if len(col) == 4 else (*col, 1.0)))
    return o


def sphere(loc, r, col, sc=(1, 1, 1), seg=10):
    bpy.ops.mesh.primitive_uv_sphere_add(location=loc, radius=r, segments=seg, ring_count=max(4, seg // 2))
    o = bpy.context.active_object
    o.scale = sc
    o.data.materials.append(mat(col))
    return o


def ground(col, size=900, z=0.0):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    o = bpy.context.active_object
    o.data.materials.append(mat(col, rough=0.9))
    return o


def rider(loc, rot=0.0, scale=1.0, shirt="D9483B", pants="3B5BA5", hat="8A5A2B", skin="F2C79A"):
    """Cavalier cubique original (proportions generiques de blocs) : tronc, tete, bras leves, chapeau."""
    root = bpy.data.objects.new("Rider", None)
    bpy.context.scene.collection.objects.link(root)
    parts = [
        ((0, 0, 1.0), (0.9, 0.5, 0.9), shirt),
        ((-0.25, 0.0, 0.35), (0.42, 0.5, 0.7), pants),
        ((0.25, 0.0, 0.35), (0.42, 0.5, 0.7), pants),
        ((0, 0, 1.85), (0.7, 0.7, 0.7), skin),
        ((0, 0, 2.27), (1.25, 1.25, 0.08), hat),
        ((0, 0, 2.42), (0.7, 0.7, 0.32), hat),
        ((-0.62, -0.05, 1.45), (0.32, 0.32, 0.95), shirt),
        ((0.62, 0.05, 1.2), (0.32, 0.32, 0.85), skin),
    ]
    objs = []
    for p, s, c in parts:
        o = box(p, s, hex_lin(c), bevel=0.04)
        o.parent = root
        objs.append(o)
    # yeux
    for x in (-0.15, 0.15):
        o = box((x, -0.36, 1.9), (0.1, 0.04, 0.14), hex_lin("2B211A"))
        o.parent = root
    # bras gauche leve (lasso) : pivot a l'epaule
    arm = objs[6]
    arm.location = (-0.75, -0.05, 1.95)
    arm.rotation_euler = (0, math.radians(-30), 0)
    root.location = loc
    root.rotation_euler = (0, 0, math.radians(rot))
    root.scale = (scale, scale, scale)
    return root


def lasso(center, r=1.2, col="E8C27A"):
    bpy.ops.mesh.primitive_torus_add(location=center, major_radius=r, minor_radius=0.06 * r)
    o = bpy.context.active_object
    o.rotation_euler = (math.radians(70), 0, 0)
    o.data.materials.append(mat(hex_lin(col)))
    return o


def dust(loc, n=6, spread=1.5, size=0.5, col="E9D9B4", seed=1):
    import random

    rnd = random.Random(seed)
    for _ in range(n):
        p = (loc[0] + rnd.uniform(-spread, spread), loc[1] + rnd.uniform(0, spread * 2), loc[2] + rnd.uniform(0, 0.6))
        sphere(p, size * rnd.uniform(0.6, 1.3), hex_lin(col), seg=8)


def look_at(cam, target):
    d = Vector(target) - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def setup(res=(1920, 1080), cam_loc=(0, -20, 8), target=(0, 0, 1), lens=50, sun_rot=(48, 0, 35), sun_e=4.2,
          sun_col=(1.0, 0.86, 0.66), sky_e=0.9, sky_col=(0.62, 0.76, 1.0), samples=48, ortho=None):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = int(os.environ.get("PUB_SAMPLES", samples))
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 4
    s.render.film_transparent = True
    s.render.resolution_x, s.render.resolution_y = res
    s.render.resolution_percentage = int(os.environ.get("PUB_PCT", 100))
    s.view_settings.view_transform = "Standard"
    s.view_settings.look = "None"
    s.view_settings.exposure = float(os.environ.get("PUB_EXPO", -0.15))
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (*sky_col, 1.0)
    bg.inputs["Strength"].default_value = sky_e
    s.world = w
    ld = bpy.data.lights.new("Sun", "SUN")
    ld.energy = sun_e
    ld.color = sun_col
    ld.angle = math.radians(6)
    sun = bpy.data.objects.new("Sun", ld)
    s.collection.objects.link(sun)
    sun.rotation_euler = tuple(math.radians(a) for a in sun_rot)
    cd = bpy.data.cameras.new("Cam")
    cd.lens = lens
    cd.clip_end = 3000
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    cam = bpy.data.objects.new("Cam", cd)
    s.collection.objects.link(cam)
    cam.location = cam_loc
    look_at(cam, target)
    s.camera = cam
    return cam


def render(path):
    s = bpy.context.scene
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def deck_z(x, y, z0=60.0):
    """Altitude de la premiere surface rencontree en descendant en (x, y) (pont du bateau, sol d'un enclos)."""
    dg = bpy.context.evaluated_depsgraph_get()
    hit, loc, *_ = bpy.context.scene.ray_cast(dg, Vector((x, y, z0)), Vector((0, 0, -1)))
    return loc.z if hit else 0.0


def variant_recolor(mapping):
    """Recolore une variante comme le jeu (Variants.lua : couleurs Main / Dark) : mapping = { "RRGGBB" d'origine :
    (r, g, b) 0-255 }. Les autres pieces (yeux, cornes, sabots) gardent leur couleur."""
    m = {k.upper(): v for k, v in mapping.items()}

    def f(h):
        v = m.get(h.upper())
        return rgb_lin(v) if v else None

    return f
