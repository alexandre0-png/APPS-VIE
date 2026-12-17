# Rodeo V5 (art bible V3) : boite a outils du lot « bateau » (bateau-zoo volant, canon de depart, ciel d'ambiance).
# Fonctions propres a ce lot (pas de v5_kit.py partage : evite les conflits avec les autres ateliers).
#
# Repere de TRAVAIL = repere du jeu (ZooDeck.lua), en STUDS : x a droite, y en haut, z vers la poupe (+Z), proue vers -Z.
# Conversion Blender (1 unite = 1 m) : X = x*K, Y = z*K, Z = y*K avec K = 1/STUDS_PER_M ; l'avant du modele est donc -Y
# (convention de tous les modeles du jeu, rodeo_kit / make_islands_v1). Le jeu remet a l'echelle (AssetGauge) et pose le
# modele grace aux mesures du manifeste (DeckUp, DeckZ).
# Pieces nommees Nom__RRGGBB ; les primitives de meme nom sont FUSIONNEES en un seul maillage (une MeshPart par couleur et
# par role) ; les helices (Helice_*) restent separees (le client les fait tourner autour de leur axe Z local).
import os, sys, json, math
import bpy
import bmesh
from mathutils import Vector, Matrix

STUDS_PER_M = 3.5
K = 1.0 / STUDS_PER_M
PREVIEW_PREFIX = "PV_"  # objets de contexte (enclos factices) : rendus, jamais exportes


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


def B(x, y, z):
    """Point du repere jeu (studs) -> Blender (m)."""
    return Vector((x * K, z * K, y * K))


def _new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _bevel(bm, width, segs=1):
    if width <= 0:
        return
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(35)]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segs, affect="EDGES", profile=0.5, clamp_overlap=True)


def box(name, hexc, c, s, bevel=0.12, rot_y=0.0, rot_x=0.0, rot_z=0.0):
    """Bloc centre c (studs), tailles s = (sx, sy, sz) en studs (repere jeu). bevel en studs (bord adouci)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(s[0] * K, s[2] * K, s[1] * K), verts=bm.verts)
    _bevel(bm, min(bevel * K, min(s) * K * 0.3))
    m = (
        Matrix.Translation(B(*c))
        @ Matrix.Rotation(-rot_y, 4, "Z")
        @ Matrix.Rotation(rot_x, 4, "X")
        @ Matrix.Rotation(rot_z, 4, "Y")
    )
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return _new_obj("%s__%s" % (name, hexc), bm)


def prism(name, hexc, p0, p1, r0, r1=None, sides=8, bevel=0.0, spin=0.0):
    """Tronc de prisme (octogone par defaut) entre deux points du repere jeu (studs). spin : rotation autour de l'axe."""
    r1 = r0 if r1 is None else r1
    a, b = B(*p0), B(*p1)
    d = b - a
    ln = d.length
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=r0 * K, radius2=r1 * K, depth=ln)
    _bevel(bm, bevel * K)
    rot = d.normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
    m = Matrix.Translation((a + b) / 2) @ rot @ Matrix.Rotation(spin + math.pi / sides, 4, "Z")
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return _new_obj("%s__%s" % (name, hexc), bm)


def ball(name, hexc, c, r, sc=(1, 1, 1), seg=8, rings=6):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r * K)
    bmesh.ops.scale(bm, vec=(sc[0], sc[2], sc[1]), verts=bm.verts)
    bmesh.ops.translate(bm, vec=B(*c), verts=bm.verts)
    return _new_obj("%s__%s" % (name, hexc), bm)


def wedge(name, hexc, c, s, slope="z-", rot_y=0.0):
    """Prisme triangulaire (fanion, toit) : base sx x sz au sol de la boite, arete haute selon l'axe donne."""
    sx, sy, sz = s[0] / 2, s[1] / 2, s[2] / 2
    bm = bmesh.new()
    if slope == "flag":  # triangle vertical dans le plan x-y (fanion), pointe vers le bas
        vs = [(-sx, sy, -sz), (sx, sy, -sz), (0, -sy, -sz), (-sx, sy, sz), (sx, sy, sz), (0, -sy, sz)]
        faces = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    else:  # toit a deux pans le long de z
        vs = [(-sx, -sy, -sz), (sx, -sy, -sz), (0, sy, -sz), (-sx, -sy, sz), (sx, -sy, sz), (0, sy, sz)]
        faces = [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)]
    v = [bm.verts.new(B(*p) - B(0, 0, 0)) for p in vs]
    for f in faces:
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = Matrix.Translation(B(*c)) @ Matrix.Rotation(-rot_y, 4, "Z")
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return _new_obj("%s__%s" % (name, hexc), bm)


def star(name, hexc, c, r, depth, points=5, axis="z"):
    """Etoile extrudee (embleme de proue), face vers -Z (avant)."""
    bm = bmesh.new()
    vs = []
    for i in range(points * 2):
        a = math.pi / 2 + i * math.pi / points
        rr = r if i % 2 == 0 else r * 0.45
        vs.append((math.cos(a) * rr, math.sin(a) * rr))
    front = [bm.verts.new(B(x, y, -depth / 2) - B(0, 0, 0)) for x, y in vs]
    back = [bm.verts.new(B(x, y, depth / 2) - B(0, 0, 0)) for x, y in vs]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(vs)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([front[i], back[i], back[j], front[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.translate(bm, vec=B(*c), verts=bm.verts)
    return _new_obj("%s__%s" % (name, hexc), bm)


def torus(name, hexc, c, R, r, axis="x"):
    """Anneau (bouee) : axe selon x (face vers les flancs) ou z (repere jeu)."""
    bpy.ops.mesh.primitive_torus_add(location=B(*c), major_segments=12, minor_segments=6, major_radius=R * K, minor_radius=r * K)
    o = bpy.context.active_object
    o.rotation_euler = {"x": (0, math.pi / 2, 0), "y": (0, 0, 0)}.get(axis, (math.pi / 2, 0, 0))
    bpy.ops.object.transform_apply(rotation=True)
    o.name = "%s__%s" % (name, hexc)
    o.data.name = o.name
    return o


def slab(name, hexc, outline, y0, y1, bevel=0.0):
    """Prisme vertical d'un contour (liste de (x, z) en studs, repere jeu, convexe ou non) entre y0 et y1. Triangule."""
    bm = bmesh.new()
    lo = [bm.verts.new(B(x, y0, z)) for x, z in outline]
    hi = [bm.verts.new(B(x, y1, z)) for x, z in outline]
    bm.faces.new(lo)
    bm.faces.new(list(reversed(hi)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([lo[i], lo[j], hi[j], hi[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _bevel(bm, bevel * K)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY", ngon_method="BEAUTY")
    return _new_obj("%s__%s" % (name, hexc), bm)


def beam(name, hexc, p0, p1, w, h, bevel=0.06):
    """Poutre de section w (horizontale) x h (verticale) entre deux points du repere jeu (studs), horizontale ou non."""
    a, b = Vector(p0), Vector(p1)
    d = b - a
    ln = d.length
    if ln < 0.05:
        return None
    yaw = math.atan2(d.x, d.z)
    pitch = math.atan2(d.y, math.hypot(d.x, d.z))
    c = (a + b) / 2
    return box(name, hexc, tuple(c), (w, h, ln), bevel=bevel, rot_y=yaw, rot_x=pitch)


def tris_of(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def merge_by_name(max_tris=9000):
    """Fusionne les objets de meme nom de base (avant « .001 ») ; un groupe trop lourd est coupe en morceaux."""
    groups = {}
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            continue
        base = o.name.split(".")[0]
        groups.setdefault(base, []).append(o)
    for base, objs in groups.items():
        chunks, cur, t = [], [], 0
        for o in objs:
            ot = tris_of(o)
            if cur and t + ot > max_tris:
                chunks.append(cur)
                cur, t = [], 0
            cur.append(o)
            t += ot
        if cur:
            chunks.append(cur)
        for k, chunk in enumerate(chunks):
            bpy.ops.object.select_all(action="DESELECT")
            for o in chunk:
                o.select_set(True)
            bpy.context.view_layer.objects.active = chunk[0]
            if len(chunk) > 1:
                bpy.ops.object.join()
            o = bpy.context.view_layer.objects.active
            nm, _, hexc = base.partition("__")
            o.name = base if k == 0 else "%s%d__%s" % (nm, k + 1, hexc)
            o.data.name = o.name
            bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")


def export_objects():
    return [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith(PREVIEW_PREFIX)]


def measure(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    mn = [min(p[i] for p in pts) for i in range(3)]
    mx = [max(p[i] for p in pts) for i in range(3)]
    return mn, mx


def export_fbx(path):
    objs = export_objects()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        for p in o.data.polygons:
            p.use_smooth = False
    bpy.context.view_layer.objects.active = objs[0]
    # memes reglages que scripts/blender_lib.export (rodeo_kit, make_islands_v1) : axes et unites identiques
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        apply_unit_scale=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
    )
    mn, mx = measure(objs)
    return {
        "parts": len(objs),
        "tris": sum(tris_of(o) for o in objs),
        "height": round(mx[2] - mn[2], 3),
        "min": [round(v, 3) for v in mn],
        "max": [round(v, 3) for v in mx],
        "names": sorted(o.name for o in objs),
        "maxPartTris": max(tris_of(o) for o in objs),
    }


# RENDU DE CONTROLE ------------------------------------------------------------------------------------------------------


def _hex_lin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)


def _colorize():
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.data.materials:
            continue
        h = o.name.split("__")[-1].split(".")[0][:6]
        try:
            col = _hex_lin(h)
        except Exception:
            col = (0.5, 0.5, 0.5, 1.0)
        m = bpy.data.materials.new(o.name)
        m.diffuse_color = col
        o.data.materials.append(m)


def render_views(path, views, res=640, ground=None, sky=(0.64, 0.80, 0.95)):
    """views = [(nom, direction (repere jeu), echelle ortho en studs, cible (repere jeu))]. Ecrit path_<nom>.png et la
    planche path.png (vues cote a cote)."""
    scene = bpy.context.scene
    res = int(os.environ.get("PV_RES", res))
    _colorize()
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light = os.environ.get("PV_LIGHT", "FLAT")
    if sh.light == "STUDIO":
        sh.studio_light = os.environ.get("PV_SL", "basic.sl")
        sh.use_world_space_lighting = True
        sh.studiolight_rotate_z = math.radians(35)
    sh.color_type = "MATERIAL"
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.cavity_ridge_factor = 0.6
    sh.cavity_valley_factor = 0.8
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    scene.display.light_direction = (0.45, -0.35, 0.82)
    scene.view_settings.view_transform = "Standard"
    scene.display.render_aa = "8"
    w = bpy.data.worlds.new("W")
    w.color = sky
    scene.world = w
    cd = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cd.type = "ORTHO"
    cd.clip_end = 2000
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    files = []
    for nm, dirv, scale, tgt in views:
        t = B(*tgt)
        d = (B(*dirv) - B(0, 0, 0)).normalized()
        cam.location = t + d * 300
        up = "Y"
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", up).to_euler()
        cd.ortho_scale = scale * K
        fp = "%s_%s.png" % (path, nm)
        scene.render.filepath = fp
        bpy.ops.render.render(write_still=True)
        files.append(fp)
    sheet(files, path + ".png")
    return files


def sheet(files, out, cols=None):
    import numpy as np

    imgs = []
    for fp in files:
        im = bpy.data.images.load(fp)
        a = np.array(im.pixels[:]).reshape(im.size[1], im.size[0], 4)
        imgs.append(a)
        bpy.data.images.remove(im)
    cols = cols or len(imgs)
    h = max(a.shape[0] for a in imgs)
    w = max(a.shape[1] for a in imgs)
    rows = (len(imgs) + cols - 1) // cols
    canvas = np.ones((rows * h, cols * w, 4))
    for i, a in enumerate(imgs):
        r, c = i // cols, i % cols
        # pixels Blender : ligne 0 en bas -> la premiere rangee de la planche est en haut
        y0 = (rows - 1 - r) * h
        canvas[y0 : y0 + a.shape[0], c * w : c * w + a.shape[1]] = a
    img = bpy.data.images.new("sheet", canvas.shape[1], canvas.shape[0], alpha=True)
    img.pixels = canvas.flatten().tolist()
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
