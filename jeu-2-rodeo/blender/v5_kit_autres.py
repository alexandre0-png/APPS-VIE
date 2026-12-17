# Rodeo ART BIBLE V3 : boite a outils du lot « animaux autres » (v5).
# Volumes organiques par LOFT (sections superellipses le long d'une ligne) : low-poly arrondi, ombrage lisse, couleur par piece.
# Conventions (identiques a rodeo_kit / make_islands_v1) : avant = -Y Blender, haut = +Z, gauche = +X (suffixe _G), pieds a z=0,
# centre x=y=0, hauteur normalisee a 1 a l'export, pieces « Nom__RRGGBB ». Export FBX : MEMES reglages que scripts/blender_lib.export.
# Chaque piece mobile a son ORIGINE a l'articulation (hanche, epaule, base du cou, racine de queue / d'aile / d'oreille).
# Usage : python v5_animaux_autres.py <dossier_sortie> [--preview <dossier>] [animal_xxx ...]
import bpy, bmesh, math, os, sys, json
from mathutils import Vector, Matrix, Euler

ARGS = sys.argv[1:]
if "--" in ARGS:
    ARGS = ARGS[ARGS.index("--") + 1:]
PREVIEW = None
if "--preview" in ARGS:
    _i = ARGS.index("--preview"); PREVIEW = ARGS[_i + 1]; del ARGS[_i:_i + 2]
OUT = ARGS[0] if ARGS else "/tmp/v5_out"
ONLY = ARGS[1:]
os.makedirs(OUT, exist_ok=True)
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)
M = {}          # manifeste
EXTRA = {}      # infos par modele (palettes de variantes...)
V = Vector


def G(k):
    return "G" if k > 0 else "D"


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------- geometrie
def _sup(a, b, n, p, flat=0.0, phase=0.0):
    out = []
    for i in range(n):
        t = 2 * math.pi * (i + phase) / n
        c, s = math.cos(t), math.sin(t)
        x = a * math.copysign(abs(c) ** (2.0 / p), c)
        y = b * math.copysign(abs(s) ** (2.0 / p), s)
        if flat and y < -b * (1 - flat):
            y = -b * (1 - flat)
        out.append((x, y))
    return out


def _frames(pts, upref=None):
    n = len(pts)
    T = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        T.append(t.normalized())
    ref = V(upref) if upref else V((0, 0, 1))
    if abs(T[0].dot(ref)) > 0.92:
        ref = V((0, -1, 0)) if abs(T[0].z) > 0.5 else V((0, 0, 1))
    up = (ref - T[0] * ref.dot(T[0])).normalized()
    F = []
    for i in range(n):
        if i > 0:
            q = T[i - 1].rotation_difference(T[i])
            up = q @ up
            up = (up - T[i] * up.dot(T[i])).normalized()
        side = T[i].cross(up).normalized()
        F.append((side, up))
    return T, F


def loft_bm(bm, secs, n=10, p=2.2, cap0=True, cap1=True, dome=0.5, upref=None, flat=0.0):
    """secs : [(centre, demi-largeur a, demi-hauteur b[, rotation de section en rad])]. Ajoute au bmesh, renvoie rien."""
    pts = [V(s[0]) for s in secs]
    T, F = _frames(pts, upref)
    rings = []
    for s, (side, up), t in zip(secs, F, T):
        c = V(s[0]); a = s[1]; b = s[2]
        if len(s) > 3 and s[3]:
            r = Matrix.Rotation(s[3], 3, t)
            side, up = r @ side, r @ up
        rings.append([bm.verts.new(c + side * x + up * y) for x, y in _sup(a, b, n, p, flat)])
    for r0, r1 in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    if cap0:
        a, b = secs[0][1], secs[0][2]
        cv = bm.verts.new(pts[0] - T[0] * min(a, b) * dome)
        for i in range(n):
            bm.faces.new((rings[0][(i + 1) % n], rings[0][i], cv))
    if cap1:
        a, b = secs[-1][1], secs[-1][2]
        cv = bm.verts.new(pts[-1] + T[-1] * min(a, b) * dome)
        for i in range(n):
            bm.faces.new((rings[-1][i], rings[-1][(i + 1) % n], cv))


def ell_bm(bm, c, r, seg=10, rings=6, rot=(0, 0, 0)):
    tmp = bmesh.new()
    bmesh.ops.create_uvsphere(tmp, u_segments=seg, v_segments=rings, radius=1.0)
    m = Matrix.Translation(V(c)) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((r[0], r[1], r[2], 1))
    bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
    _merge(bm, tmp)


def box_bm(bm, c, size, rot=(0, 0, 0), bev=0.3, seg=2):
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    bmesh.ops.scale(tmp, vec=V(size), verts=tmp.verts)
    if bev > 0:
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=min(size) * bev * 0.5, segments=seg, affect="EDGES", profile=0.5)
    m = Matrix.Translation(V(c)) @ Euler(rot).to_matrix().to_4x4()
    bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
    _merge(bm, tmp)


def _merge(bm, tmp):
    mp = {}
    for v in tmp.verts:
        mp[v] = bm.verts.new(v.co)
    for f in tmp.faces:
        try:
            bm.faces.new([mp[v] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


REG = []


def make(name, hexc, build, pivot=None, smooth=True):
    """build(bm) remplit le bmesh. Cree l'objet « name__HEX » avec origine au pivot (articulation)."""
    bm = bmesh.new()
    build(bm)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    full = "%s__%s" % (name, hexc.upper())
    me = bpy.data.meshes.new(full)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = smooth
    o = bpy.data.objects.new(full, me)
    bpy.context.scene.collection.objects.link(o)
    if pivot is not None:
        pv = V(pivot)
        me.transform(Matrix.Translation(-pv))
        o.location = pv
    REG.append(o)
    return o


def loft(name, hexc, secs, pivot=None, **kw):
    return make(name, hexc, lambda bm: loft_bm(bm, secs, **kw), pivot=pivot if pivot is not None else secs[0][0])


def ell(name, hexc, c, r, pivot=None, seg=10, rings=6, rot=(0, 0, 0)):
    return make(name, hexc, lambda bm: ell_bm(bm, c, r, seg, rings, rot), pivot=pivot if pivot is not None else c)


def box(name, hexc, c, size, pivot=None, rot=(0, 0, 0), bev=0.3, seg=2):
    return make(name, hexc, lambda bm: box_bm(bm, c, size, rot, bev, seg), pivot=pivot if pivot is not None else c)


def tube(p0, p1, r0, r1, n=8):
    """sections d'un tronc conique simple (a utiliser dans loft_bm)."""
    return [(p0, r0, r0), (p1, r1, r1)]


def curve(pts, radii, flat=1.0):
    """sections le long d'une polyligne, rayons interpoles (flat = rapport b/a)."""
    return [(p, r, r * flat) for p, r in zip(pts, radii)]


def bez(p0, p1, p2, k=5):
    """points d'une courbe de Bezier quadratique."""
    p0, p1, p2 = V(p0), V(p1), V(p2)
    return [((1 - t) ** 2) * p0 + 2 * (1 - t) * t * p1 + (t ** 2) * p2 for t in [i / (k - 1) for i in range(k)]]


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------- organes communs
SURF_PREFIX = ("Tete", "Masque", "Visage")


def _surface_hit(origin, direction):
    """premier impact du rayon sur les surfaces de tete deja creees (Tete*, Masque*, Visage*)."""
    best = None
    for o in REG:
        if not o.name.startswith(SURF_PREFIX):
            continue
        loc = o.location
        ok, hit, nrm, idx = o.ray_cast(origin - loc, direction)
        if ok:
            hw = hit + loc
            dist = (hw - origin).length
            if best is None or dist < best[0]:
                best = (dist, hw)
    return best[1] if best else None


def eye(k, c, r, white_r=None, col="1B1B22", glint="FFFFFF", rot=(0, 0, 0), look=(0, -1, 0.15), name="Oeil", sink=0.3):
    """Oeil-perle noir + reflet blanc (style de la planche cible). c = position visee, r = (rx, ry, rz).
    L'oeil est pose SUR la surface de la tete : rayon lance depuis l'exterieur (direction -look) vers c."""
    lv = V(look).normalized()
    c = V(c)
    hit = _surface_hit(c + lv * 3.0, -lv)
    if hit is not None:
        c = hit - lv * r[1] * sink
    q = lv.to_track_quat("-Y", "Z")
    rot = q.to_euler()
    ell(name + "_" + G(k), col, c, r, seg=10, rings=6, rot=rot)
    side = lv.cross(V((0, 0, 1)))
    side = side.normalized() if side.length > 1e-4 else V((1, 0, 0))
    gc = c + lv * r[1] * 0.75 + V((0, 0, r[2] * 0.4)) + side * (r[0] * 0.25)
    gr = (white_r or max(r) * 0.32)
    ell(name + "Reflet_" + G(k), glint, gc, (gr, gr * 0.7, gr), seg=6, rings=4)


def ear(k, base, tip_dir, length, width, thick, col, inner=None, name="Oreille", curl=0.0, p=2.0):
    """Oreille en feuille : base -> pointe. inner = couleur de l'interieur (piece separee, meme groupe)."""
    b = V(base); d = V(tip_dir).normalized()
    secs = [(b, width * 0.45, thick), (b + d * length * 0.35, width * 0.5, thick * 0.9),
            (b + d * length * 0.75 + V((0, curl * length, 0)), width * 0.32, thick * 0.7),
            (b + d * length + V((0, curl * length * 1.4, 0)), width * 0.08, thick * 0.4)]
    loft(name + "_" + G(k), col, secs, pivot=b, n=8, p=p, upref=(0, -1, 0))
    if inner:
        off = V((0, -thick * 0.55, 0))
        isecs = [(s[0] + off + d * length * 0.05, s[1] * 0.62, s[2] * 0.5) for s in secs[:-1]]
        loft(name + "Int_" + G(k), inner, isecs, pivot=b, n=8, p=p, upref=(0, -1, 0))


def leg(name, col, hip, foot_y, knee_dy, r_top, r_knee, r_ank, foot_h, hoof=None, paw=None, hind=False, top_up=0.0,
        lx_out=0.0, n=9):
    """Patte : loft hanche -> genou -> cheville -> sol. hoof = (couleur, hauteur) ou paw = (couleur, longueur)."""
    h = V(hip)
    ztop = h.z
    x = h.x
    fz = foot_h
    ky = h.y + knee_dy
    # retours 2 (S8) : pattes ARTICULEES et musclees (plus de « poteaux ») : epaule / cuisse renflee qui se fond dans le
    # corps, coude ou grasset, jarret marque vers l'arriere, canon fin, boulet ; largeur (a) un peu moindre que la
    # profondeur (b) en haut pour une jonction epaule-patte douce.
    if hind:
        secs = [(V((x, h.y, ztop + top_up)), r_top * 0.8, r_top * 0.95),
                (V((x, h.y - r_top * 0.05, ztop - 0.03)), r_top * 1.08, r_top * 1.4),
                (V((x, h.y + r_top * 0.2, lerp(ztop, fz, 0.3))), r_top * 0.92, r_top * 1.12),
                (V((x + lx_out * 0.6, ky + r_knee * 1.6, lerp(ztop, fz, 0.58))), r_knee * 0.95, r_knee * 1.05),
                (V((x + lx_out, foot_y + r_ank * 0.6, lerp(ztop, fz, 0.82))), r_ank * 0.92, r_ank),
                (V((x + lx_out, foot_y, fz)), r_ank * 1.05, r_ank * 1.08)]
    else:
        secs = [(V((x, h.y, ztop + top_up)), r_top * 0.8, r_top * 0.9),
                (V((x, h.y + r_top * 0.05, ztop - 0.03)), r_top * 1.05, r_top * 1.3),
                (V((x, h.y + r_top * 0.22, lerp(ztop, fz, 0.3))), r_top * 0.9, r_top * 1.08),
                (V((x + lx_out * 0.6, ky + r_knee * 0.3, lerp(ztop, fz, 0.58))), r_knee, r_knee * 1.05),
                (V((x + lx_out, foot_y - r_ank * 0.15, lerp(ztop, fz, 0.84))), r_ank * 0.92, r_ank),
                (V((x + lx_out, foot_y, fz)), r_ank * 1.05, r_ank * 1.08)]
    loft(name, col, secs, pivot=(x, h.y, ztop), n=n, p=2.2, dome=0.3)
    if hoof:
        hc, hh = hoof
        r = r_ank * 1.15
        loft(name + "_Sabot", hc, [(V((x + lx_out, foot_y - r * 0.08, fz + 0.005)), r * 0.98, r * 0.95), (V((x + lx_out, foot_y - r * 0.15, 0.0)), r * 1.12, r * 1.1)],
             pivot=(x + lx_out, foot_y, fz), n=9, p=2.6, dome=0.08, upref=(0, -1, 0))
    if paw:
        pc, pl = paw
        r = r_ank * 1.25
        ell(name + "_Pied", pc, (x + lx_out, foot_y - pl * 0.3, r * 0.62), (r * 1.05, pl * 0.75, r * 0.62), pivot=(x + lx_out, foot_y, fz), seg=10, rings=5)


# ---------------------------------------------------------------- normalisation, export, rendus
def _tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def normalize():
    bpy.context.view_layer.update()
    objs = list(REG)
    pts = [o.matrix_world @ V(c) for o in objs for c in o.bound_box]
    zmin = min(p.z for p in pts); h = max(p.z for p in pts) - zmin
    cx = (min(p.x for p in pts) + max(p.x for p in pts)) / 2
    cy = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    f = 1.0 / h
    Mt = Matrix.Scale(f, 4) @ Matrix.Translation((-cx, -cy, -zmin))
    for o in objs:
        o.matrix_world = Mt @ o.matrix_world
        s = o.scale.copy()
        o.data.transform(Matrix.Diagonal((s.x, s.y, s.z, 1)))
        o.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ V(c) for o in objs for c in o.bound_box]
    return pts


def export(path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in REG:
        o.select_set(True)
    bpy.context.view_layer.objects.active = REG[0]
    n = len(REG)
    tris = sum(_tris(o) for o in REG)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE",
                             add_leaf_bones=False, bake_anim=False)
    return n, tris


def _hex_lin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)


def _setup_render(objs, recolor=None):
    scene = bpy.context.scene
    mats = {}
    for o in objs:
        h = o.name.split("__")[-1].split(".")[0]
        if recolor:
            h = recolor.get(h, h)
        o.data.materials.clear()
        if h not in mats:
            try:
                col = _hex_lin(h)
            except Exception:
                col = (0.5, 0.5, 0.5, 1)
            m = bpy.data.materials.new("m" + h); m.diffuse_color = col; mats[h] = m
        o.data.materials.append(mats[h])
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light = "STUDIO"; sh.studio_light = os.environ.get("V5LIGHT", "paint.sl"); sh.color_type = "MATERIAL"; sh.show_cavity = True; sh.cavity_type = "WORLD"
    sh.cavity_ridge_factor = 0.4; sh.cavity_valley_factor = 0.6
    sh.show_shadows = True; sh.shadow_intensity = 0.35
    scene.display.light_direction = (0.45, -0.35, 0.82)
    scene.view_settings.view_transform = "Standard"
    scene.display.render_aa = "16"
    if not scene.world:
        w = bpy.data.worlds.new("W"); scene.world = w
    scene.world.color = (0.78, 0.86, 0.93)


def render_views(path, pts, size=480, recolor=None, views=None):
    scene = bpy.context.scene
    _setup_render(REG, recolor)
    if "Sol" not in bpy.data.objects:
        bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -0.002)); g = bpy.context.active_object; g.name = "Sol"
        gm = bpy.data.materials.new("sol"); gm.diffuse_color = _hex_lin("E6DFC8"); g.data.materials.append(gm)
    xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
    L = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs), 0.8)
    if "Cam" in bpy.data.objects:
        cam = bpy.data.objects["Cam"]; cd = cam.data
    else:
        cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); scene.collection.objects.link(cam)
    scene.camera = cam; cd.type = "ORTHO"
    views = views or [("3q", (1.0, -1.25, 1.05)), ("course", (0.0, 1.0, 1.6)), ("dessus", (0.001, 0.0, 1.0))]
    scene.render.resolution_x = size; scene.render.resolution_y = size
    tgt = V((0, 0, (max(zs) + min(zs)) / 2)); files = []
    for nm, dirv in views:
        d = V(dirv).normalized(); cam.location = tgt + d * 20
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        cd.ortho_scale = L * 1.25
        fp = path + "_" + nm + ".png"; scene.render.filepath = fp
        bpy.ops.render.render(write_still=True); files.append(fp)
    return files


def animal(fn):
    if ONLY and fn.__name__ not in ONLY:
        return fn
    reset(); REG.clear()
    fn()
    pts = normalize()
    n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
    mn = [round(min(p[i] for p in pts), 3) for i in range(3)]
    mx = [round(max(p[i] for p in pts), 3) for i in range(3)]
    entry = {"parts": n, "tris": t, "height": round(mx[2] - mn[2], 3), "min": mn, "max": mx,
             "pieces": sorted(o.name for o in REG)}
    entry.update(EXTRA.pop(fn.__name__, {}))
    M[fn.__name__] = entry
    print("%-24s pieces=%d tris=%d L/H=%.2f W/H=%.2f" % (fn.__name__, n, t, (mx[1] - mn[1]), (mx[0] - mn[0])))
    if n > 80 or t > 3500:
        print("ATTENTION limites depassees :", fn.__name__)
    if PREVIEW:
        files = render_views(os.path.join(PREVIEW, fn.__name__), pts)
        for vi, var in enumerate(entry.get("variants", [])[1:4]):
            render_views(os.path.join(PREVIEW, fn.__name__ + "_var%d" % (vi + 1)), pts, size=320, recolor=var["recolor"],
                         views=[("3q", (1.0, -1.25, 1.05))])
    return fn


def variants(name, roles, palettes):
    """roles : { 'main': [hex de base...], 'dark': [...], 'light': [...] } ; palettes : [(cle, nom, main, dark, light)].
    Ecrit dans le manifeste les palettes de variantes et la table de recoloration hex->hex (lisible par le jeu)."""
    out = []
    for key, label, mh, dh, lh in palettes:
        rec = {}
        for role, hx in (("main", mh), ("dark", dh), ("light", lh)):
            for i, src in enumerate(roles.get(role, [])):
                rec[src.upper()] = _shade(hx, i)
        out.append({"key": key, "name": label, "main": mh, "dark": dh, "light": lh, "recolor": rec})
    EXTRA.setdefault(name, {})["variants"] = out
    EXTRA[name]["roles"] = {k: [h.upper() for h in v] for k, v in roles.items()}


def _shade(hx, i):
    """i-eme nuance d'une couleur de role (0 = elle-meme, 1 = un peu plus sombre, 2 = plus claire)."""
    r, g, b = int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16)
    k = [1.0, 0.82, 1.12, 0.7][i % 4]
    return "%02X%02X%02X" % tuple(max(0, min(255, int(c * k))) for c in (r, g, b))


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
