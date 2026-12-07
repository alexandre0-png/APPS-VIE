# Rodeo : boite a outils commune des scripts d'animaux (jungle / desert / canyon / neige).
# Convention identique au Lion v3/v4 : devant = -Y, origine au sol, hauteur normalisee a 1, <= 40 pieces,
# pieces nommees Nom__RRGGBB (le chargeur du jeu applique la couleur du suffixe), aucune animation.
# Style : voxel / low-poly. Blocs a bords legerement arrondis (bevel), spheres a peu de facettes, yeux blancs + pupille + sourcils.
# Usage dans un script de biome :  from rodeo_kit import *   puis   @animal  def animal_xxx(): ...   puis   finish("nom_manifest")
# Ligne de commande d'un script de biome :  python make_xxx_v1.py <dossier_sortie> [--preview <dossier>] [animal_id ...]
import sys, json, os, math
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
import blender_lib
from blender_lib import reset, export, cyl, cone
import bpy
from mathutils import Vector

ARGS = sys.argv[1:]
if "--" in ARGS: ARGS = ARGS[ARGS.index("--") + 1:]
PREVIEW = None
if "--preview" in ARGS:
    _i = ARGS.index("--preview"); PREVIEW = ARGS[_i + 1]; del ARGS[_i:_i + 2]
OUT = ARGS[0]; ONLY = ARGS[1:]; M = {}
os.makedirs(OUT, exist_ok=True)
if PREVIEW: os.makedirs(PREVIEW, exist_ok=True)

def _nb(fn, *a, **k):
    old = os.environ.get("BEVEL"); os.environ["BEVEL"] = "0"
    try: return fn(*a, **k)
    finally:
        if old is None: os.environ.pop("BEVEL", None)
        else: os.environ["BEVEL"] = old

def _fin_bevel(o, name, hexc, width):
    o.name = "%s__%s" % (name, hexc); o.data.name = o.name
    if width > 0:
        m = o.modifiers.new("b", "BEVEL"); m.width = width; m.segments = 1; m.limit_method = "ANGLE"; m.angle_limit = math.radians(35)
        bpy.context.view_layer.objects.active = o; o.select_set(True)
        try: bpy.ops.object.modifier_apply(modifier="b")
        except Exception: pass
    return o

def blk(name, hexc, loc, size, rot=(0, 0, 0), bevel=0.2):
    """Bloc a bords legerement arrondis. size = (largeur x, longueur y, hauteur z)."""
    bpy.ops.mesh.primitive_cube_add(location=loc); o = bpy.context.active_object
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2); o.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    w = max(0.004, min(size) * bevel * 0.5)
    return _fin_bevel(o, name, hexc, w)

def sph(name, hexc, loc, r, sc=(1, 1, 1), seg=8, rings=6, rot=(0, 0, 0)):
    """Ellipsoide low-poly facette (r en unite, sc = etirement par axe)."""
    bpy.ops.mesh.primitive_uv_sphere_add(location=loc, segments=seg, ring_count=rings, radius=r); o = bpy.context.active_object
    o.scale = sc; o.rotation_euler = rot; bpy.ops.object.transform_apply(scale=True, rotation=True)
    return _fin_bevel(o, name, hexc, 0)

def prism(name, hexc, p0, p1, r0, r1, v=6):
    """Tronc conique facette entre deux points (pattes, queues, cornes, becs)."""
    a, b = Vector(p0), Vector(p1); d = b - a; ln = d.length
    if ln < 1e-6: return None
    rot = tuple(d.normalized().to_track_quat("Z", "Y").to_euler())
    return cone(name, hexc, tuple((a + b) / 2), r0, r1, ln, rot, v)

def G(k): return "G" if k > 0 else "D"

def leg(name, c, x, y, ztop, w, d=None, foot=None, fh=0.05, taper=0.8):
    """Patte en bloc (haut ztop, largeur w, profondeur d) avec pied optionnel plus large (couleur foot)."""
    d = d or w
    z0 = fh if foot else 0
    h = ztop - z0
    blk(name, c, (x, y, z0 + h / 2), (w, d, h), bevel=0.25)
    if foot:
        blk(name + "Pied", foot, (x, y - d * 0.12, fh / 2), (w * 1.1, d * 1.3, fh), bevel=0.3)

def eyes(cx, cy, cz, hx, hy, hz, s=0.05, mood="calm", side=0.62, up=0.25, white="FFFFFF", pupil="1A1A1A", brow="2A1E16", fwd=0.0):
    """Yeux (blanc + pupille) et sourcils sur la face avant (y = cy - hy) d'une tete de demi-tailles (hx,hy,hz).
    mood : calm | angry | happy | sad | sly. fwd decale vers l'avant."""
    s *= 1.35
    for k in (-1, 1):
        x = k * hx * side; y = cy - hy + 0.004 - fwd; z = cz + hz * up
        blk("Oeil" + G(k), white, (x, y, z), (s * 1.0, s * 0.55, s * 1.15), bevel=0.25)
        blk("Pupille" + G(k), pupil, (x - k * s * 0.08, y - s * 0.3, z - s * 0.02), (s * 0.55, s * 0.3, s * 0.75), bevel=0.2)
        tilt = {"calm": 0.0, "angry": 0.5, "happy": -0.25, "sad": -0.5, "sly": 0.3}[mood]
        # sourcil : plus bas vers le centre quand "angry" (rotation autour de Y)
        blk("Sourcil" + G(k), brow, (x, y - 0.002, z + s * 0.95), (s * 1.5, s * 0.4, s * 0.38), (0, k * tilt, 0), bevel=0.3)

def eyes_side(cx, cy, cz, hx, s=0.05, mood="calm", white="FFFFFF", pupil="1A1A1A", brow="2A1E16"):
    """Yeux de profil (oiseaux, herbivores a yeux lateraux) : centres a (cx +/- hx, cy, cz), regardent vers -Y."""
    s *= 1.35
    for k in (-1, 1):
        x = cx + k * hx
        blk("Oeil" + G(k), white, (x, cy, cz), (s * 0.55, s * 1.05, s * 1.05), bevel=0.25)
        blk("Pupille" + G(k), pupil, (x + k * s * 0.34, cy - s * 0.2, cz), (s * 0.3, s * 0.6, s * 0.7), bevel=0.2)
        tilt = {"calm": 0.0, "angry": 0.5, "happy": -0.25, "sad": -0.5, "sly": 0.3}[mood]
        blk("Sourcil" + G(k), brow, (x + k * s * 0.05, cy - s * 0.1, cz + s * 0.85), (s * 0.4, s * 1.5, s * 0.36), (tilt * 0.9, 0, 0), bevel=0.3)

# ---------- normalisation, export, apercu ----------
def normalize():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    zmin = min(p.z for p in pts); h = max(p.z for p in pts) - zmin; f = 1.0 / h
    for o in objs:
        o.location = (o.location.x * f, o.location.y * f, (o.location.z - zmin) * f); o.scale = (o.scale.x * f,) * 3
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, scale=True)
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return max(p.z for p in pts) - min(p.z for p in pts), pts

def _hex_lin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)

def _render_views(path, pts):
    scene = bpy.context.scene
    for o in scene.objects:
        if o.type != "MESH": continue
        h = o.name.split("__")[-1].split(".")[0]
        try: col = _hex_lin(h)
        except Exception: col = (0.5, 0.5, 0.5, 1.0)
        m = bpy.data.materials.new(o.name); m.diffuse_color = (col[0], col[1], col[2], 1.0); o.data.materials.append(m)
        for p in o.data.polygons: p.use_smooth = False
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading; sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_cavity = False; sh.show_shadows = True
    sh.studio_light = "Default" if "Default" in [s.name for s in bpy.context.preferences.studio_lights] else sh.studio_light
    scene.view_settings.view_transform = "Standard"
    scene.display.render_aa = "8"
    w = bpy.data.worlds.new("W"); w.color = (0.62, 0.78, 0.92); scene.world = w
    # sol
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, -0.004)); g = bpy.context.active_object
    gm = bpy.data.materials.new("sol"); gm.diffuse_color = (0.42, 0.55, 0.28, 1); g.data.materials.append(gm)
    xs = [p.x for p in pts]; ys = [p.y for p in pts]
    cx = (min(xs) + max(xs)) / 2; cy = (min(ys) + max(ys)) / 2
    L = max(max(xs) - min(xs), max(ys) - min(ys), 1.0)
    cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); scene.collection.objects.link(cam); scene.camera = cam
    cd.type = "ORTHO"
    views = [("3q", (1, -1.15, 0.55), 1.0), ("profil", (1, 0, 0.12), 1.0), ("course", (0, 1, 0.9), 1.0)]
    scene.render.resolution_x = 520; scene.render.resolution_y = 520
    tgt = Vector((cx, cy, 0.5)); files = []
    for nm, dirv, _ in views:
        d = Vector(dirv).normalized(); cam.location = tgt + d * 12
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        cd.ortho_scale = max(L * 1.12, 1.25)
        fp = path + "_" + nm + ".png"; scene.render.filepath = fp; bpy.ops.render.render(write_still=True); files.append(fp)
    import numpy as np
    imgs = []
    for fp in files:
        im = bpy.data.images.load(fp); a = np.array(im.pixels[:]).reshape(im.size[1], im.size[0], 4); imgs.append(a)
    sheet = np.concatenate(imgs, axis=1)
    out = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0], alpha=True)
    out.pixels = sheet.flatten().tolist(); out.filepath_raw = path + ".png"; out.file_format = "PNG"; out.save()
    for fp in files: os.remove(fp)

def animal(fn):
    if ONLY and fn.__name__ not in ONLY: return fn
    reset(); fn(); h, pts = normalize()
    n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
    names = sorted(set(o.name.split("__")[0].split(".")[0] for o in bpy.context.scene.objects))
    mn = [round(min(p[i] for p in pts), 2) for i in range(3)]; mx = [round(max(p[i] for p in pts), 2) for i in range(3)]
    M[fn.__name__] = {"parts": n, "tris": t, "height": round(h, 2), "min": mn, "max": mx}
    if n > 40: print("ATTENTION %s : %d pieces (> 40)" % (fn.__name__, n))
    if PREVIEW: _render_views(os.path.join(PREVIEW, fn.__name__), pts)
    return fn

def finish(manifest):
    p = os.path.join(OUT, manifest + ".json")
    old = {}
    if os.path.exists(p):
        try: old = json.load(open(p))
        except Exception: old = {}
    old.update(M); json.dump(old, open(p, "w"), indent=1)
    print(json.dumps({k: (v["parts"], v["tris"], v["min"], v["max"]) for k, v in M.items()}))

def chain(name, hexc, pts, r0, r1, v=6, joints=True, hexc_tip=None):
    """Chaine de troncs coniques raccordes par de petites spheres (queues, cornes, cous). Rayon r0 -> r1 le long de la chaine."""
    n = len(pts) - 1
    for i in range(n):
        ra = r0 + (r1 - r0) * i / n; rb = r0 + (r1 - r0) * (i + 1) / n
        prism(name, hexc_tip if (hexc_tip and i == n - 1) else hexc, pts[i], pts[i + 1], ra, rb, v)
        if joints and i < n - 1: sph(name + "J", hexc, pts[i + 1], rb * 1.02, seg=6, rings=4)

def quad_legs(c, xs, yf, yb, ztop, w, d=None, foot=None, fh=0.05, ztop_back=None):
    for k in (-1, 1):
        leg("PatteAv" + G(k), c, k * xs, yf, ztop, w, d, foot, fh)
        leg("PatteAr" + G(k), c, k * xs, yb, ztop_back or ztop, w * 1.05, d, foot, fh)
