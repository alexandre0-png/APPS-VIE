# Rodeo V5 (ART BIBLE V3) : boite a outils du lot « animaux de base » (buffle, zebre, elephant, girafe, lion, rhinoceros,
# hippopotame, autruche, crocodile, gorille, tigre).
# Conventions (identiques a rodeo_kit / make_islands_v1) : avant = -Y Blender, gauche = +X (suffixe G), pieds a z = 0,
# centre en x = y = 0, 1 unite = 1 m. Pieces = objets maillage separes nommes « Nom__RRGGBB » ; ORIGINE de chaque piece
# mobile a son articulation (haut des pattes, base du cou, arriere de la tete, racine de la queue, base des oreilles).
# Export FBX : MEMES reglages que scripts/blender_lib.export (apply_unit_scale, FACE, sans os ni animation).
# Volumes : blocs a bords arrondis (bevel 1-2 segments), effiles (taper) pour des silhouettes douces ; normales lissees
# par angle (bords arrondis lisses, faces planes nettes), comme la planche cible.
import bpy, bmesh, math, os, sys, json
from mathutils import Vector, Matrix, Euler

ARGS = sys.argv[1:]
if "--" in ARGS:
    ARGS = ARGS[ARGS.index("--") + 1:]
PREVIEW = None
if "--preview" in ARGS:
    _i = ARGS.index("--preview"); PREVIEW = ARGS[_i + 1]; del ARGS[_i:_i + 2]
OUT = ARGS[0] if ARGS else "."
ONLY = ARGS[1:]
os.makedirs(OUT, exist_ok=True)
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)
M = {}
PALETTES = {}  # id -> {variante: {hexBase: hexVariante}}


def G(k):
    return "G" if k > 0 else "D"


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _new_obj(name, hexc, bm, origin):
    me = bpy.data.meshes.new("%s__%s" % (name, hexc))
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(o)
    o.location = origin
    _weighted_normals(o)
    return o


def _weighted_normals(o):
    """Normales ponderees par l'aire : faces planes nettes, chanfreins lisses (aspect arrondi, sans facettes)."""
    m = o.modifiers.new("wn", "WEIGHTED_NORMAL"); m.mode = "FACE_AREA"; m.weight = 80; m.keep_sharp = True
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        try:
            bpy.ops.object.modifier_apply(modifier="wn")
        except Exception as e:
            print("weighted normal", e)


def box(name, hexc, c, size, taper=(1.0, 1.0), shift=(0.0, 0.0), bevel=0.3, seg=2, rot=(0, 0, 0), piv=(0, 0, 0),
        btaper=(1.0, 1.0)):
    """Bloc arrondi de centre c (la rotation tourne autour du centre). size = (x, y, z) ; taper = echelle (x, y) de la
    face du haut, btaper = de la face du bas ; shift = decalage (x, y) de la face du haut (fraction de la taille) ;
    piv = point d'articulation en fraction de la taille ((0,0,0.5) = milieu du haut) : l'ORIGINE de l'objet y est placee."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        if v.co.z > 0:
            v.co.x *= taper[0]; v.co.y *= taper[1]
            v.co.x += shift[0]; v.co.y += shift[1]
        else:
            v.co.x *= btaper[0]; v.co.y *= btaper[1]
        v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
    if bevel > 0:
        w = bevel * min(size) * 0.5
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=w, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
    R = Euler(rot, "XYZ").to_matrix()
    org = Vector(c) + R @ Vector((piv[0] * size[0], piv[1] * size[1], piv[2] * size[2]))
    for v in bm.verts:
        v.co = R @ v.co + Vector(c) - org
    return _new_obj(name, hexc, bm, org)


def along(base, ang_x, length, t=0.5):
    """Point a la fraction t d'un segment partant de base, incline de ang_x vers l'avant (-Y)."""
    return tuple(Vector(base) + Vector((0, -math.sin(ang_x), math.cos(ang_x))) * length * t)


def shell(src, name, hexc, planes, d=0.014, origin=None):
    """Couche collee a la surface d'une piece (rayures, taches, plaques) : copie de `src` gonflee de d le long des
    normales, decoupee par des plans [(point, normale)] (on garde le cote OPPOSE a la normale). Origine = celle de src."""
    bpy.context.view_layer.update()
    bm = bmesh.new(); bm.from_mesh(src.data)
    mw = src.matrix_world
    bm.normal_update()
    for v in bm.verts:
        v.co = mw @ (v.co + v.normal * d)
    for co, no in planes:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(co), plane_no=Vector(no).normalized(), clear_outer=True)
    if not bm.faces:
        bm.free(); return None
    org = Vector(origin) if origin else src.matrix_world.translation.copy()
    for v in bm.verts:
        v.co = v.co - org
    return _new_obj(name, hexc, bm, org)


def wedge_planes(y, zlow, lean=0.0, spread=0.12, axis_x=None):
    """Plans d'une rayure en coin (large en haut, pointe en bas) dans le plan YZ : sommet A = (y, zlow), axe incline de
    `lean` (rad, > 0 vers l'arriere +Y), demi-ouverture `spread`. axis_x : (signe, xmin) pour ne garder qu'un flanc."""
    A = Vector((0, y, zlow))
    t1, t2 = lean - spread, lean + spread
    n1 = Vector((0, math.cos(t1), -math.sin(t1)))
    n2 = Vector((0, math.cos(t2), -math.sin(t2)))
    pl = [(A, -n1), (A, n2), (A, Vector((0, 0, -1)))]
    if axis_x:
        sg, xmin = axis_x
        pl.append((Vector((sg * xmin, 0, 0)), Vector((-sg, 0, 0))))
    return pl


def band_planes(axis, a, b):
    """Garde la tranche a <= coord(axis) <= b (axis = 0 x, 1 y, 2 z)."""
    n = Vector((0, 0, 0)); n[axis] = 1
    pa = Vector((0, 0, 0)); pa[axis] = a
    pb = Vector((0, 0, 0)); pb[axis] = b
    return [(pa, -n), (pb, n)]


def patch_planes(center, axis, r, sides=6, rot=0.0, depth=0.2, sx=1.0):
    """Tache polygonale (prisme convexe a `sides` cotes) centree sur `center`, vue le long de `axis` (normale sortante)."""
    C = Vector(center); A = Vector(axis).normalized()
    u = A.cross(Vector((0, 0, 1)) if abs(A.z) < 0.9 else Vector((0, 1, 0))).normalized(); w = A.cross(u).normalized()
    pl = [(C - A * depth, -A)]
    for i in range(sides):
        a = rot + 2 * math.pi * i / sides
        n = u * math.cos(a) * (1 / sx) + w * math.sin(a)
        n.normalize()
        rr = r * (sx if abs(math.cos(a)) > 0.5 else 1.0)
        pl.append((C + n * r * (1 + 0.15 * math.sin(3 * a + rot)), n))
    return pl


def ell(name, hexc, c, radii, seg=10, rings=6, rot=(0, 0, 0), piv=None):
    """Ellipsoide low-poly. piv = point d'origine (monde) ; defaut = centre."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    R = Euler(rot, "XYZ").to_matrix()
    c = Vector(c)
    org = Vector(piv) if piv else c
    for v in bm.verts:
        v.co = R @ Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2])) + c - org
    return _new_obj(name, hexc, bm, org)


def tube(name, hexc, p0, p1, r0, r1, verts=8, cap=True, squash=1.0):
    """Tronc de cone entre p0 et p1 (origine en p0 : racine). squash ecrase la section en X local."""
    a, b = Vector(p0), Vector(p1); d = b - a; ln = d.length
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=verts, radius1=r0, radius2=r1, depth=ln)
    q = d.normalized().to_track_quat("Z", "Y").to_matrix()
    for v in bm.verts:
        v.co.x *= squash
        v.co.z += ln / 2
        v.co = q @ v.co
    return _new_obj(name, hexc, bm, a)


def chain(name, hexc, pts, r0, r1, verts=8, joints=True):
    """Chaine de troncs (queue, trompe, cornes) fusionnee en UNE piece ; origine au premier point."""
    bm = bmesh.new()
    n = len(pts) - 1
    a0 = Vector(pts[0])
    for i in range(n):
        ra = r0 + (r1 - r0) * i / n; rb = r0 + (r1 - r0) * (i + 1) / n
        a, b = Vector(pts[i]), Vector(pts[i + 1]); d = b - a; ln = d.length
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=verts, radius1=ra, radius2=rb, depth=ln)
        q = d.normalized().to_track_quat("Z", "Y").to_matrix()
        for v in tmp.verts:
            v.co.z += ln / 2
            v.co = q @ v.co + a - a0
        if joints and i < n - 1:
            bmesh.ops.create_uvsphere(tmp, u_segments=verts, v_segments=4, radius=rb * 1.0,
                                      matrix=Matrix.Translation(b - a0))
        _append(bm, tmp)
    return _new_obj(name, hexc, bm, a0)


def spline(pts, per=3):
    """Catmull-Rom : lisse une polyligne de controle (per sous-points par segment)."""
    P = [Vector(p) for p in pts]; out = []
    for i in range(len(P) - 1):
        p0 = P[max(i - 1, 0)]; p1 = P[i]; p2 = P[i + 1]; p3 = P[min(i + 2, len(P) - 1)]
        for s in range(per):
            t = s / per; t2 = t * t; t3 = t2 * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-1])
    return [tuple(v) for v in out]


def sweep(name, hexc, pts, radii, verts=8, squash=1.0, origin=None, cap=True):
    """Tube lisse le long d'une polyligne (cornes, queues, trompe, cou) : un anneau par point, rayon radii[i]
    (liste ou (r0, r1) interpole). squash : ecrasement lateral (X). Origine = premier point (racine) ou origin."""
    P = [Vector(p) for p in pts]; n = len(P)
    if not isinstance(radii, (list, tuple)) or len(radii) != n:
        r0, r1 = radii
        radii = [r0 + (r1 - r0) * i / (n - 1) for i in range(n)]
    org = Vector(origin) if origin else P[0]
    bm = bmesh.new(); rings = []
    prev_side = None
    for i in range(n):
        t = (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
        up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((0, 1, 0))
        side = t.cross(up).normalized()
        if prev_side is not None and side.dot(prev_side) < 0:
            side = -side
        prev_side = side
        up2 = side.cross(t).normalized()
        ring = []
        for j in range(verts):
            a = 2 * math.pi * j / verts
            off = side * (math.cos(a) * radii[i] * squash) + up2 * (math.sin(a) * radii[i])
            ring.append(bm.verts.new(P[i] + off - org))
        rings.append(ring)
    for i in range(n - 1):
        for j in range(verts):
            a, b = rings[i][j], rings[i][(j + 1) % verts]
            c, d = rings[i + 1][(j + 1) % verts], rings[i + 1][j]
            bm.faces.new((a, b, c, d))
    if cap:
        f0 = bm.faces.new(list(reversed(rings[0])))
        f1 = bm.faces.new(rings[-1])
        # bouts arrondis : petit dome au bout
        for f, ring, sgn in ((f1, rings[-1], 1), ):
            ce = bmesh.ops.poke(bm, faces=[f])["verts"][0]
            t = (P[-1] - P[-2]).normalized()
            ce.co += t * radii[-1] * 0.8
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _new_obj(name, hexc, bm, org)


def _append(bm, other):
    me = bpy.data.meshes.new("_tmp"); other.to_mesh(me); other.free()
    bm.from_mesh(me); bpy.data.meshes.remove(me)


def join(name, hexc, objs, origin=None):
    """Fusionne des pieces de meme couleur (rayures, taches) en une seule ; origine = origin ou centre."""
    objs = [o for o in objs if o]
    if not objs:
        return None
    bpy.context.view_layer.update()
    bm = bmesh.new()
    pts = []
    for o in objs:
        for v in o.data.vertices:
            pts.append(o.matrix_world @ v.co)
    org = Vector(origin) if origin else sum(pts, Vector()) / len(pts)
    for o in objs:
        tmp = bmesh.new(); tmp.from_mesh(o.data)
        mw = o.matrix_world
        for v in tmp.verts:
            v.co = mw @ v.co - org
        _append(bm, tmp)
        me = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
    return _new_obj(name, hexc, bm, org)


def mirror(fn):
    """Appelle fn(k) pour k = +1 (gauche, +X) et -1 (droite)."""
    return [fn(1), fn(-1)]


EYE_SEG = [8, 5]  # retours 2 : (8, 5) au lieu de (10, 6) pour tenir le budget de triangles


# ---------------------------------------------------------------- yeux : style planche cible (noir brillant + reflet)
def eye_pair(cx, cy, cz, dx, r=0.07, look=(0, -1, 0), white=None, lid=None, brow=None, brow_tilt=0.0, out=0.0):
    """Yeux ronds noirs avec reflet blanc, poses sur une face orientee vers `look` (avant ou cote). dx = demi-ecart.
    white : liseré blanc derriere l'oeil (yeux plus expressifs). brow : sourcil (couleur)."""
    for k in (1, -1):
        x = cx + k * dx
        lk = Vector((look[0] * k if abs(look[0]) > 0 else 0, look[1], look[2])).normalized()
        base = Vector((x, cy, cz))
        if white:
            ell("Oeil" + G(k), white, tuple(base - lk * 0.0), (r * 1.25, r * 1.25, r * 1.35), seg=EYE_SEG[0], rings=EYE_SEG[1])
        ell("Pupille" + G(k), "1B1712", tuple(base + lk * (r * 0.35 if white else 0.0)), (r, r, r * 1.12), seg=EYE_SEG[0], rings=EYE_SEG[1])
        hl = base + lk * (r * (1.25 if white else 0.9)) + Vector((k * -r * 0.0, 0, r * 0.45)) + Vector((-k * r * 0.25, 0, 0)) * (1 if abs(look[1]) > 0.5 else 0)
        ell("Reflet" + G(k), "FFFFFF", tuple(hl), (r * 0.32, r * 0.32, r * 0.32), seg=6, rings=4)
        if brow:
            box("Sourcil" + G(k), brow, (x, cy + lk.y * -0.0 + (lk * r * 0.6).y, cz + r * 1.7), (r * 1.9, r * 0.6, r * 0.55),
                rot=(0, k * brow_tilt, 0), bevel=0.5, seg=1)


# ---------------------------------------------------------------- normalisation, origine, manifest, rendu
def _mesh_objs():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def _bounds(objs):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx, pts


def center_ground():
    """Pieds a z = 0, centre x = y = 0 (boite englobante)."""
    objs = _mesh_objs()
    mn, mx, _ = _bounds(objs)
    off = Vector((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z))
    for o in objs:
        o.location = o.location + off


def export(path):
    bpy.ops.object.select_all(action="DESELECT")
    objs = _mesh_objs()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    n = len(objs)
    tris = 0
    for o in objs:
        o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE",
                             add_leaf_bones=False, bake_anim=False)
    return n, tris


def _hex_lin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)


def _apply_colors(mapping=None):
    for o in _mesh_objs():
        h = o.name.split("__")[-1].split(".")[0]
        if mapping and h in mapping:
            h = mapping[h]
        try:
            col = _hex_lin(h)
        except Exception:
            col = (0.5, 0.5, 0.5, 1.0)
        m = bpy.data.materials.new(o.name + "_m"); m.diffuse_color = col
        o.data.materials.clear(); o.data.materials.append(m)


def _setup_render(size):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light = "STUDIO"; sh.studio_light = "outdoor.sl"; sh.studiolight_rotate_z = math.radians(-35); sh.color_type = "MATERIAL"; sh.show_cavity = True
    sh.cavity_type = "WORLD"; sh.curvature_ridge_factor = 0.6; sh.curvature_valley_factor = 0.4
    sh.show_shadows = True; sh.shadow_intensity = 0.35
    sh.show_specular_highlight = False
    scene.display.light_direction = (0.45, -0.35, 0.82)
    scene.view_settings.view_transform = "Standard"; scene.view_settings.exposure = 0.25
    scene.display.render_aa = "16"
    scene.render.resolution_x = size; scene.render.resolution_y = size
    scene.render.film_transparent = False
    w = bpy.data.worlds.get("W") or bpy.data.worlds.new("W"); w.color = (0.93, 0.92, 0.89); scene.world = w
    if not bpy.data.objects.get("Sol"):
        bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
        me = bpy.data.meshes.new("Sol"); bm.to_mesh(me); bm.free()
        g = bpy.data.objects.new("Sol", me); scene.collection.objects.link(g); g.location = (0, 0, -0.002)
        gm = bpy.data.materials.new("sol"); gm.diffuse_color = (0.80, 0.76, 0.62, 1); me.materials.append(gm)
    cam = bpy.data.objects.get("Cam")
    if not cam:
        cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); scene.collection.objects.link(cam)
        cd.type = "ORTHO"
    scene.camera = cam
    return scene, cam


def render_views(path, mapping=None, size=640, only=None):
    """Vue 3/4 haut, vue de dessus et vue « jeu » (inclinee 60 deg, vue de derriere, petite taille)."""
    _apply_colors(mapping)
    objs = [o for o in _mesh_objs() if o.name != "Sol"]
    mn, mx, _ = _bounds(objs)
    scene, cam = _setup_render(size)
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    L = max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z)
    tgt = Vector((cx, cy, (mx.z) * 0.45))
    files = []
    views = (("3q", (-1.0, -1.25, 0.95), 1.15), ("dessus", (0.0, 0.0001, 1.0), 1.1), ("profil", (1, 0, 0.08), 1.1))
    for nm, dirv, k in views[:only or 3]:
        d = Vector(dirv).normalized(); cam.location = tgt + d * 30
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = L * k
        fp = path + "_" + nm + ".png"; scene.render.filepath = fp
        bpy.ops.render.render(write_still=True); files.append(fp)
    return files


def compose(files, out, cols=None, labels=None):
    import numpy as np
    imgs = []
    for fp in files:
        im = bpy.data.images.load(fp)
        a = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)
        imgs.append(a); bpy.data.images.remove(im)
    h = max(i.shape[0] for i in imgs); w = max(i.shape[1] for i in imgs)
    cols = cols or len(imgs)
    rows = (len(imgs) + cols - 1) // cols
    sheet = np.ones((rows * h, cols * w, 4), dtype=np.float32)
    for i, a in enumerate(imgs):
        r, c = i // cols, i % cols
        r = rows - 1 - r  # images Blender : origine en bas
        sheet[r * h:r * h + a.shape[0], c * w:c * w + a.shape[1]] = a
    img = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0], alpha=True)
    img.pixels = sheet.flatten().tolist(); img.filepath_raw = out; img.file_format = "PNG"; img.save()
    bpy.data.images.remove(img)


# ---------------------------------------------------------------- enregistrement
def pieces_list():
    """[nom_sans_suffixe, x, y_avant] : centre de la boite de chaque piece (x gauche = +, y avant = -), comme le
    fixture voxel_v1_parts.json (lu par tests/art_animaux_base.luau avec AnimGroups.classify)."""
    out = []
    for o in _mesh_objs():
        mn, mx, _ = _bounds([o])
        c = (mn + mx) / 2
        out.append([o.name.split("__")[0], round(c.x, 3), round(c.y, 3), o.name.split("__")[1][:6]])
    return sorted(out)


def animal(palettes=None):
    """Decorateur : construit, centre, exporte, enregistre (manifest) et rend l'animal. palettes = fonction -> dict."""
    def deco(fn):
        if ONLY and fn.__name__ not in ONLY:
            return fn
        reset(); fn(); center_ground()
        objs = _mesh_objs()
        mn, mx, _ = _bounds(objs)
        n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
        pal = palettes() if palettes else {}
        corps = [o for o in objs if o.name.split("__")[0] == "Corps"]
        back = round((_bounds(corps)[1].z - mn.z) / (mx.z - mn.z), 3) if corps else None
        M[fn.__name__] = {"parts": n, "tris": t, "height": round(mx.z - mn.z, 3), "back": back,
                          "min": [round(v, 3) for v in mn], "max": [round(v, 3) for v in mx],
                          "pieces": pieces_list(), "palettes": pal}
        print("%s : %d pieces, %d triangles, %.2f x %.2f x %.2f, dos %s" % (fn.__name__, n, t, mx.x - mn.x, mx.y - mn.y, mx.z - mn.z, back))
        if os.environ.get("TRIS"):
            tl = []
            for o in objs:
                o.data.calc_loop_triangles(); tl.append((len(o.data.loop_triangles), o.name))
            print("  tris:", sorted(tl, reverse=True)[:int(os.environ.get("TRIS"))])
        if n > 80 or t > 3500:
            print("ATTENTION %s hors limites (%d pieces, %d tris)" % (fn.__name__, n, t))
        if PREVIEW:
            base = os.path.join(PREVIEW, fn.__name__)
            files = render_views(base)
            compose(files, base + ".png")
            for f in files:
                os.remove(f)
            # variantes : vue 3/4 de chaque palette (planche par espece)
            if pal:
                vfiles = []
                for key, mp in pal.items():
                    fp = render_views(base + "_v_" + key, mp, size=320, only=1)
                    vfiles.append(fp[0])
                compose(vfiles, base + "_variantes.png", cols=5)
                for f in vfiles:
                    os.remove(f)
        return fn
    return deco


def finish(manifest):
    p = os.path.join(OUT, manifest + ".json")
    old = {}
    if os.path.exists(p):
        try:
            old = json.load(open(p))
        except Exception:
            old = {}
    old.update(M)
    json.dump(old, open(p, "w"), indent=1, sort_keys=True)


# =====================================================================================================================
# RETOURS 2 (S8, « meilleur graphisme des animaux ») : volumes organiques. Corps, cous, tetes et pattes en LOFT (sections
# superellipses le long d'une ligne, interpolees en Catmull-Rom, bouts en dome) au lieu de blocs : croupes et epaules
# arrondies, cou raccorde au corps, pattes articulees (cuisse / jarret / canon / sabot) au lieu de « poteaux ».
def _cr(vals, per):
    """Catmull-Rom sur des tuples de meme longueur (per sous-points par segment)."""
    out = []
    n = len(vals)
    for i in range(n - 1):
        p0 = vals[max(i - 1, 0)]; p1 = vals[i]; p2 = vals[i + 1]; p3 = vals[min(i + 2, n - 1)]
        for s in range(per):
            t = s / per; t2 = t * t; t3 = t2 * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                    + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(len(p1))))
    out.append(tuple(vals[-1]))
    return out


def loft(name, hexc, st, verts=12, n=2.3, per=2, origin=None, dome=(0.6, 0.6), smooth_only=True, bulge=None):
    """Volume organique. st = [(x, y, z, demi_largeur, demi_haut_dessus, demi_haut_dessous), ...] le long de la ligne
    (sections perpendiculaires a la tangente ; « dessus » = cote du haut du monde). n : exposant de superellipse (2 =
    ellipse, 3 = plus carre). dome : arrondi des bouts (fraction du rayon ; 0 = coupe plate). bulge(i_ring, angle) ->
    facteur optionnel (plis, muscles). Origine = origin ou premier point."""
    S = _cr([tuple(s) for s in st], per) if per > 1 else [tuple(s) for s in st]
    P = [Vector(s[:3]) for s in S]; m = len(S)
    org = Vector(origin) if origin else P[0]
    bm = bmesh.new()

    # reperes par transport parallele (pas de retournement sur les lignes verticales : pattes, cous)
    T = [(P[min(i + 1, m - 1)] - P[max(i - 1, 0)]).normalized() for i in range(m)]
    t0 = T[0]
    sd = t0.cross(Vector((0, 0, 1))) if abs(t0.z) < 0.85 else t0.cross(Vector((0, -1, 0)))
    if abs(t0.z) >= 0.85 and sd.x < 0:
        sd = -sd
    SIDES = []
    for i in range(m):
        sd = (sd - T[i] * sd.dot(T[i])).normalized()
        SIDES.append(sd.copy())

    def frame(i):
        t = T[i]; side = SIDES[i]
        up = side.cross(t).normalized()
        return t, side, up

    def ring(c, side, up, hw, ht, hb, ri):
        r = []
        for j in range(verts):
            a = 2 * math.pi * j / verts
            ca, sa = math.cos(a), math.sin(a)
            ex = math.copysign(abs(ca) ** (2.0 / n), ca)
            ez = math.copysign(abs(sa) ** (2.0 / n), sa)
            f = bulge(ri, a) if bulge else 1.0
            r.append(bm.verts.new(c + side * (ex * hw * f) + up * (ez * (ht if sa > 0 else hb) * f) - org))
        return r

    rings = []
    for i in range(m):
        t, side, up = frame(i)
        rings.append(ring(P[i], side, up, S[i][3], S[i][4], S[i][5], i))
    for i in range(m - 1):
        for j in range(verts):
            a, b = rings[i][j], rings[i][(j + 1) % verts]
            c, d = rings[i + 1][(j + 1) % verts], rings[i + 1][j]
            bm.faces.new((a, b, c, d))
    # bouts en dome (deux anneaux retrecis + pointe)
    for end, idx, sgn in ((0, 0, -1), (1, m - 1, 1)):
        k = dome[end]
        t, side, up = frame(idx)
        s = S[idx]
        rr = min(s[3], (s[4] + s[5]) / 2)
        last = rings[idx]
        if k > 0:
            for fr, sc in ((0.45, 0.8), (0.8, 0.45)):
                c = P[idx] + t * (sgn * rr * k * fr)
                nr = ring(c, side, up, s[3] * sc, s[4] * sc, s[5] * sc, idx)
                for j in range(verts):
                    a, b = last[j], last[(j + 1) % verts]
                    cc, d = nr[(j + 1) % verts], nr[j]
                    bm.faces.new((a, b, cc, d) if sgn > 0 else (d, cc, b, a))
                last = nr
            tip = bm.verts.new(P[idx] + t * (sgn * rr * k) + up * ((s[4] - s[5]) * 0.25) - org)
            for j in range(verts):
                a, b = last[j], last[(j + 1) % verts]
                bm.faces.new((a, b, tip) if sgn > 0 else (b, a, tip))
        else:
            bm.faces.new(list(last) if sgn > 0 else list(reversed(last)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if smooth_only:
        me = bpy.data.meshes.new("%s__%s" % (name, hexc))
        bm.to_mesh(me); bm.free()
        for p in me.polygons:
            p.use_smooth = True
        o = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(o)
        o.location = org
        return o
    return _new_obj(name, hexc, bm, org)


def limb(name, hexc, pts, radii, verts=8, squash=1.0, per=2, dome=(0.5, 0.35), extra=(), origin=None):
    """Membre articule lisse (une seule piece) : ligne pts (articulations), rayons radii (largeur X = r*squash).
    extra : volumes a fusionner (muscles : objets deja crees). Origine = premier point (epaule / hanche)."""
    st = [(p[0], p[1], p[2], r * squash, r, r) for p, r in zip(pts, radii)]
    o = loft(name, hexc, st, verts=verts, n=2.0, per=per, dome=dome, origin=origin or pts[0])
    if extra:
        org = tuple(o.location)
        o = join(name, hexc, [o] + list(extra), origin=org)
        for p in o.data.polygons:
            p.use_smooth = True
    return o


def hoof_leg(av, k, hexc, hoofc, top, knee, fetl, foot, r_top, r_knee, r_low, hoof_h=0.12, hoof_r=None, front=True,
             muscle=None, verts=8, hoof_name="Sabot", flare=1.15):
    """Patte d'ongule articulee : epaule/hanche (top, dans le corps) -> coude/grasset (knee) -> boulet (fetl) -> pied.
    muscle = (centre, rayons) : epaule ou cuisse arrondie fusionnee dans la patte. Sabot = piece a part (evase)."""
    ex = []
    if muscle:
        ex.append(ell("m", hexc, muscle[0], muscle[1], seg=8, rings=6))
    pts = [top, knee, fetl, (foot[0], foot[1], foot[2] + hoof_h * 0.9)]
    rr = [r_top, r_knee, r_low, r_low * 0.95]
    o = limb("Patte_" + av + G(k), hexc, pts, rr, verts=verts, squash=0.92, extra=ex)
    if hoofc:
        hr = hoof_r or r_low * flare
        _hoof(hoof_name + "_" + av + G(k), hoofc, foot, hr, hoof_h, verts)
    return o


def _hoof(name, hexc, foot, r, h, verts=8):
    """Sabot : tronc de cone evase (plus large en bas), bords arrondis ; origine en haut."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r * 1.08, radius2=r * 0.86, depth=h)
    for v in bm.verts:
        v.co.y *= 1.1
        v.co.z += h / 2
    top = Vector((foot[0], foot[1], foot[2] + h))
    for v in bm.verts:
        v.co = v.co + Vector((foot[0], foot[1], foot[2])) - top
    return _new_obj(name, hexc, bm, top)


def paw_leg(av, k, hexc, pawc, top, mid, low, r_top, r_mid, r_low, paw_r=None, muscle=None, verts=8, name_paw="Pied",
            paw_len=1.35):
    """Patte de carnivore effilee (epaule/cuisse ronde -> poignet fin) + pied ovale (piece « Pied ») pose au sol."""
    ex = []
    if muscle:
        ex.append(ell("m", hexc, muscle[0], muscle[1], seg=8, rings=6))
    pr = paw_r or r_low * 1.25
    pts = [top, mid, low, (low[0], low[1] - 0.01, pr * 0.9)]
    o = limb("Patte_" + av + G(k), hexc, pts, [r_top, r_mid, r_low, r_low * 0.95], verts=verts, squash=0.9, extra=ex)
    if pawc:
        ell(name_paw + "_" + av + G(k), pawc, (low[0], low[1] - pr * 0.25, pr * 0.62), (pr * 1.02, pr * paw_len, pr * 0.66),
            seg=8, rings=5, piv=(low[0], low[1], pr * 1.1))
    return o
