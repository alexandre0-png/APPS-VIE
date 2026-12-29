# Lib Ski : primitives bmesh, neige, finalisation (pieces Nom__RRGGBB__cle, 1 unite = 1 stud, pivot au sol centre, devant = -Y),
# export FBX et apercu Cycles.  Usage depuis un make_*.py : from lib_ski import *
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix, Euler, noise
HERE = os.path.dirname(os.path.abspath(__file__))
TEXDIR = os.path.normpath(os.path.join(HERE, "..", "textures"))
FBXDIR = os.path.normpath(os.path.join(HERE, "..", "fbx"))
PREVDIR = os.path.normpath(os.path.join(HERE, "..", "apercu"))
os.makedirs(FBXDIR, exist_ok=True); os.makedirs(PREVDIR, exist_ok=True)
TILE = {"crepi": 8, "pierre": 6, "tuile": 5, "bois": 4, "tissu": 3, "herbe": 6, "metal": 4, "rocher": 8, "ecorce": 4, "terre": 8,
        "neige": 6, "aiguilles": 3, "rondins": 4, "bardeaux": 4, "caoutchouc": 2, "toile": 3}
PARTS = []
V = Vector

def prune():
    keep = []
    for o in PARTS:
        try:
            if o.name in bpy.data.objects: keep.append(o)
        except ReferenceError: pass
    PARTS[:] = keep

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); PARTS.clear(); _mats.clear()

def srgb2lin(c): return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def hex2rgb(h): return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))

def _reg(bm, name, hexc, key, smooth, mw=None, recalc=True):
    if mw is not None: bmesh.ops.transform(bm, matrix=mw, verts=bm.verts)
    if recalc: bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("t"); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(o)
    o["pname"] = name; o["hex"] = hexc; o["key"] = key or ""; o["smooth"] = -1 if smooth is None else smooth
    PARTS.append(o); return o

def _mw(loc, rot, size):
    return Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1))

def bevel_bm(bm, w, seg=1):
    if w > 0: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=w, segments=seg, affect="EDGES")

def box(name, hexc, key, loc, size, rot=(0, 0, 0), bev=0.0, smooth=35):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts: v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
    bevel_bm(bm, bev)
    return _reg(bm, name, hexc, key, smooth, _mw(loc, rot, (1, 1, 1)))

def cyl(name, hexc, key, loc, r, h, seg=12, rot=(0, 0, 0), r2=None, caps=True, smooth=40, ry=None):
    """cylindre / tronc de cone centre sur loc, axe Z local ; r2 = rayon haut (def. r) ; ry = rayon Y (ellipse)"""
    bm = bmesh.new(); r2 = r if r2 is None else r2
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r, radius2=r2, depth=h)
    if ry is not None:
        for v in bm.verts: v.co.y *= ry / r
    return _reg(bm, name, hexc, key, smooth, _mw(loc, rot, (1, 1, 1)))

def rod(name, hexc, key, p0, p1, r0, r1=None, seg=8, caps=True, smooth=40):
    """barre entre deux points (rayon r0 -> r1)"""
    a = V(p0); b = V(p1); d = b - a; L = d.length; r1 = r0 if r1 is None else r1
    q = V((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r0, radius2=r1, depth=L)
    return _reg(bm, name, hexc, key, smooth, Matrix.Translation((a + b) / 2) @ q)

def sph(name, hexc, key, loc, radii, seg=12, rings=8, rot=(0, 0, 0), smooth=60):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    return _reg(bm, name, hexc, key, smooth, _mw(loc, rot, radii))

def poly(name, hexc, key, pts, z0, z1, smooth=35, mw=None, bev=0.0):
    """prisme vertical : polygone (x,y) extrude de z0 a z1"""
    bm = bmesh.new(); a = [bm.verts.new((x, y, z0)) for x, y in pts]; b = [bm.verts.new((x, y, z1)) for x, y in pts]
    bm.faces.new(a[::-1]); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[i], a[j], b[j], b[i]))
    bevel_bm(bm, bev)
    return _reg(bm, name, hexc, key, smooth, mw)

def prism_x(name, hexc, key, pts, x0, x1, smooth=35):
    """prisme le long de X : polygone (y,z) extrude de x0 a x1 (pignons, profils de toit)"""
    bm = bmesh.new(); a = [bm.verts.new((x0, y, z)) for y, z in pts]; b = [bm.verts.new((x1, y, z)) for y, z in pts]
    bm.faces.new(a[::-1]); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[i], a[j], b[j], b[i]))
    return _reg(bm, name, hexc, key, smooth)

def prism_y(name, hexc, key, pts, y0, y1, smooth=35):
    """prisme le long de Y : polygone (x,z) extrude de y0 a y1"""
    bm = bmesh.new(); a = [bm.verts.new((x, y0, z)) for x, z in pts]; b = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[j], a[i], b[i], b[j]))
    return _reg(bm, name, hexc, key, smooth)

def lathe(name, hexc, key, prof, seg=24, smooth=50, loc=(0, 0, 0)):
    """solide de revolution autour de Z : prof = [(r,z)...] ouvert ou ferme (r=0 aux extremites -> pole)"""
    bm = bmesh.new(); rows = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        rows.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z)) if r > 1e-6 else None for r, z in prof])
    pole = {}
    for j, (r, z) in enumerate(prof):
        if r <= 1e-6: pole[j] = bm.verts.new((0, 0, z))
    def vv(i, j): return pole[j] if j in pole else rows[i % seg][j]
    for i in range(seg):
        for j in range(len(prof) - 1):
            q = [vv(i, j), vv(i, j + 1), vv(i + 1, j + 1), vv(i + 1, j)]
            qq = []
            for v in q:
                if v not in qq: qq.append(v)
            if len(qq) >= 3: bm.faces.new(qq)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    return _reg(bm, name, hexc, key, smooth, Matrix.Translation(loc))

def mesh_raw(name, hexc, key, verts, faces, smooth=35, recalc=True):
    bm = bmesh.new(); vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        try: bm.faces.new([vs[i] for i in f])
        except ValueError: pass
    return _reg(bm, name, hexc, key, smooth, None, recalc)

def fbm3(p, seed, octv=3):
    t = 0.0; a = 1.0; tot = 0.0; q = V(p) + V((seed * 17.3, seed * 9.1, seed * 5.7))
    for i in range(octv):
        t += a * noise.noise(q * (2 ** i)); tot += a; a *= 0.5
    return t / tot

def rock(name, hexc, key, loc, radii, seed=1, sub=3, amp=0.28, freq=1.4, boxy=1.0, strata=0.0, flat_base=True, smooth=None, ridge=0.0, taper=0.0, rot=(0, 0, 0), terrace=0.0, tsteps=7):
    """bloc/falaise : icosphere deplacee par bruit fractal, forme plus ou moins carree (boxy<1), strates, base plate"""
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    for v in bm.verts:
        d = v.co.normalized()
        if boxy != 1.0: d = V([math.copysign(abs(c) ** boxy, c) for c in d])
        n = fbm3(d * freq, seed, 4)
        if ridge: n += ridge * (abs(fbm3(d * freq * 2.3, seed + 5, 3)) - 0.3)
        p = d * (1.0 + amp * n)
        if strata: p.z += strata * math.sin((p.z + 0.2 * n) * 9.0) * 0.12
        if terrace:
            zz = (p.z + 1) / 2 * tsteps; fl = math.floor(zz); fr = zz - fl; fr = fr ** 0.35 if fr < 1 else fr
            p.z = ((fl + fr) / tsteps) * 2 - 1 + (p.z - (((fl + fr) / tsteps) * 2 - 1)) * (1 - terrace)
            k2 = 1.0 + 0.10 * terrace * (1 if int(fl) % 2 == 0 else -1); p.x *= k2; p.y *= k2
        if taper: k = 1.0 - taper * max(0.0, (p.z + 1) / 2); p.x *= k; p.y *= k
        v.co = p
    for v in bm.verts:
        v.co.x *= radii[0]; v.co.y *= radii[1]; v.co.z *= radii[2]
        if flat_base and v.co.z < -radii[2] * 0.55: v.co.z = -radii[2] * 0.55
    # recale le point bas a z=0 localement
    zmin = min(v.co.z for v in bm.verts)
    for v in bm.verts: v.co.z -= zmin
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    return _reg(bm, name, hexc, key, smooth, Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4())

def snow_on(src, name="Neige", hexc="FAFAFA", key="neige", thr=0.5, thick=0.45, seed=3, patch=0.2, minz=0.0, smooth=55, lump=0.5, srcs=None, nscale=0.35):
    """calotte de neige : faces regardant vers le haut de `src`, decollees de `thick` (variable), epaissies vers l'interieur"""
    bm = bmesh.new(); bm.from_mesh(src.data); bm.normal_update()
    sel = []
    for f in bm.faces:
        c = f.calc_center_median()
        t = thr + patch * noise.noise(c * nscale + V((seed, seed * 2, 0)))
        if f.normal.z > t and c.z > minz: sel.append(f)
    if not sel: bm.free(); return None
    b2 = bmesh.new(); vm = {}
    nrm = {}
    for f in sel:
        for v in f.verts: nrm.setdefault(v.index, V((0, 0, 0))); nrm[v.index] += f.normal
    for f in sel:
        fv = []
        for v in f.verts:
            if v.index not in vm:
                n = nrm[v.index].normalized(); k = thick * (1.0 + lump * noise.noise(v.co * 0.6 + V((seed, 0, seed))))
                vm[v.index] = b2.verts.new(v.co + V((0, 0, 1)) * k * 0.6 + n * k * 0.5)
            fv.append(vm[v.index])
        try: b2.faces.new(fv)
        except ValueError: pass
    bmesh.ops.recalc_face_normals(b2, faces=b2.faces)
    bmesh.ops.solidify(b2, geom=b2.faces[:], thickness=-thick * 1.4)
    bm.free()
    return _reg(b2, name, hexc, key, smooth, None)

def snow_slab(name, origin, U, Vv, lu, lv, thick=0.8, seed=1, cell=2.2, sink=0.25, edge=0.55, hexc="FAFAFA", key="neige", lump=0.35, smooth=60, droop=0.0):
    """dalle de neige sur un plan (toit) : origine = centre, U/Vv = axes unitaires (largeur, pente), epaisseur variable, bords arrondis"""
    U = V(U).normalized(); Vv = V(Vv).normalized(); N = U.cross(Vv).normalized()
    if N.z < 0: N = -N
    nu = max(3, int(lu / cell)); nv = max(3, int(lv / cell)); bm = bmesh.new(); grid = []
    for j in range(nv + 1):
        row = []
        for i in range(nu + 1):
            u = (i / nu - 0.5) * lu; v = (j / nv - 0.5) * lv
            p = V(origin) + U * u + Vv * v
            bd = (i in (0, nu)) or (j in (0, nv))
            h = thick * (1.0 + lump * noise.noise(p * 0.45 + V((seed, seed, 0)))) * (edge if bd else 1.0)
            if j == 0 and droop: h += droop * (0.5 + 0.5 * noise.noise(p * 0.8 + V((seed, 0, 3))))
            row.append(bm.verts.new(p + N * h))
        grid.append(row)
    for j in range(nv):
        for i in range(nu): bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    # ceinture + fond
    ring = []
    for i in range(nu): ring.append((0, i))
    for j in range(nv): ring.append((j, nu))
    for i in range(nu, 0, -1): ring.append((nv, i))
    for j in range(nv, 0, -1): ring.append((j, 0))
    bot = []
    for (j, i) in ring:
        p = grid[j][i].co; bot.append(bm.verts.new(p - N * ((p - V(origin)).dot(N) + sink + (droop * 0.5 if j == 0 else 0))))
    for k in range(len(ring)):
        a = ring[k]; b = ring[(k + 1) % len(ring)]
        bm.faces.new((grid[a[0]][a[1]], bot[k], bot[(k + 1) % len(ring)], grid[b[0]][b[1]]))
    bm.faces.new(bot[::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _reg(bm, name, hexc, key, smooth, None)

# ---------------------------------------------------------------- finalisation
def _bbox(objs):
    lo = V((1e9,) * 3); hi = V((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            lo = V((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z))); hi = V((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi

def _mat_export(key):
    if key not in _mats:
        m = bpy.data.materials.new(key); m.use_nodes = True; n = m.node_tree.nodes; p = os.path.join(TEXDIR, key + ".png")
        if os.path.exists(p):  # textures d'aperçu absentes du dépôt : matériau nommé seul (Roblox ignore les matériaux du FBX)
            i = n.new("ShaderNodeTexImage"); i.image = bpy.data.images.load(p); m.node_tree.links.new(i.outputs[0], n["Principled BSDF"].inputs["Base Color"])
        _mats[key] = m
    return _mats[key]
_mats = {}

def finalize(dims=None, center=True):
    """regroupe les pieces identiques (nom, couleur, cle), recale (pivot au sol, centre emprise), met a l'echelle `dims` (L,H,P),
    projette les UV en studs, applique materiaux et lissage. Retourne la liste des objets."""
    groups = {}
    prune()
    for o in PARTS:
        groups.setdefault((o["pname"], o["hex"], o["key"], o["smooth"]), []).append(o)
    objs = []
    for (pn, hx, ky, sm), lst in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in lst: o.select_set(True)
        bpy.context.view_layer.objects.active = lst[0]
        if len(lst) > 1: bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = f"{pn}__{hx}" + (f"__{ky}" if ky else ""); o.data.name = o.name
        o["pname"] = pn; o["hex"] = hx; o["key"] = ky; o["smooth"] = sm; objs.append(o)
    lo, hi = _bbox(objs); sz = hi - lo
    cx = (lo.x + hi.x) / 2 if center else 0; cy = (lo.y + hi.y) / 2 if center else 0
    sx = dims[0] / sz.x if dims and dims[0] else 1.0; sy = dims[2] / sz.y if dims and dims[2] else 1.0; sz_ = dims[1] / sz.z if dims and dims[1] else 1.0
    for o in objs:
        me = o.data
        for v in me.vertices:
            w = o.matrix_world @ v.co
            v.co = V(((w.x - cx) * sx, (w.y - cy) * sy, (w.z - lo.z) * sz_))
        o.matrix_world = Matrix.Identity(4); me.update()
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges[:])
        if o["key"]:
            L = bm.loops.layers.uv.verify(); s = TILE[o["key"]]
            for f in bm.faces:
                n = f.normal; a = [abs(n.x), abs(n.y), abs(n.z)]; ax = a.index(max(a))
                for l in f.loops:
                    p = l.vert.co; u, v = ((p.y, p.z), (p.x, p.z), (p.x, p.y))[ax]; l[L].uv = (u / s, v / s)
        bm.to_mesh(me); bm.free()
        me.materials.clear()
        if o["key"]: me.materials.append(_mat_export(o["key"]))
        bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
        if o["smooth"] < 0: bpy.ops.object.shade_flat()
        else:
            bpy.ops.object.shade_smooth()
            try: bpy.ops.object.shade_smooth_by_angle(angle=math.radians(o["smooth"]))
            except Exception: pass
    return objs

def stats():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs); lo, hi = _bbox(objs)
    return len(objs), tris, hi - lo, lo, hi

def export(name, dims=None, preview=True, views=None):
    objs = finalize(dims)
    n, tris, d, lo, hi = stats()
    if dims: assert abs(d.x - dims[0]) < 0.01 and abs(d.z - dims[1]) < 0.01 and abs(d.y - dims[2]) < 0.01, (name, tuple(d), dims)
    assert n <= 40, (name, 'pieces', n)
    assert abs(lo.z) < 1e-3, name
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(filepath=os.path.join(FBXDIR, name + ".fbx"), use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
    print(f"{name}: pieces={n} tris={tris} dim=({d.x:.2f},{d.z:.2f},{d.y:.2f}) z0={lo.z:.3f}", flush=True)
    if preview: render(name, views)
    return n, tris, d

# ---------------------------------------------------------------- rendu
def _rmat(o):
    pn, hx, ky = o["pname"], o["hex"], o["key"]; m = bpy.data.materials.new(o.name); m.use_nodes = True
    nt = m.node_tree; nodes = nt.nodes; L = nt.links; pb = nodes["Principled BSDF"]
    col = [srgb2lin(c) for c in hex2rgb(hx)] + [1.0]
    rough = 0.55; metal = 0.0
    if ky == "metal": rough, metal = 0.35, 0.85
    if ky in ("neige",): rough = 0.5
    if ky == "caoutchouc": rough = 0.85
    if pn in ("Caisse", "Toit", "Peint"): rough = 0.28; pb.inputs["Coat Weight"].default_value = 0.6; pb.inputs["Coat Roughness"].default_value = 0.1
    if pn == "Alu": rough, metal = 0.32, 0.9
    if pn in ("Lueur", "Fenetres", "Lueurs"):
        pb.inputs["Base Color"].default_value = col
        pb.inputs["Emission Color"].default_value = col; pb.inputs["Emission Strength"].default_value = 6.0
    elif pn.startswith("Vitre"):
        pb.inputs["Base Color"].default_value = col; pb.inputs["Roughness"].default_value = 0.05; pb.inputs["Transmission Weight"].default_value = 0.85
    else:
        if ky and os.path.exists(os.path.join(TEXDIR, ky + ".png")):
            im = nodes.new("ShaderNodeTexImage"); im.image = bpy.data.images.load(os.path.join(TEXDIR, ky + ".png"))
            mx = nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs[0].default_value = 1.0
            mx.inputs[7].default_value = col; L.new(im.outputs[0], mx.inputs[6]); L.new(mx.outputs[2], pb.inputs["Base Color"])
            bp = nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = 0.35 if ky != "neige" else 0.12; bp.inputs["Distance"].default_value = 0.08
            L.new(im.outputs[0], bp.inputs["Height"]); L.new(bp.outputs[0], pb.inputs["Normal"])
        else: pb.inputs["Base Color"].default_value = col
        pb.inputs["Roughness"].default_value = rough; pb.inputs["Metallic"].default_value = metal
        if ky == "neige": pb.inputs["Subsurface Weight"].default_value = 0.35; pb.inputs["Subsurface Radius"].default_value = (1.0, 0.5, 0.35); pb.inputs["Subsurface Scale"].default_value = 0.3
    return m

def render(name, views=None, res=(640, 480), samples=24):
    sc = bpy.context.scene
    for o in [o for o in sc.objects if o.type == "MESH"]:
        o.data.materials.clear(); o.data.materials.append(_rmat(o))
    n, tris, d, lo, hi = stats(); ctr = (lo + hi) / 2; diag = max(d.length, 1.0)
    # sol de neige + ombre
    bpy.ops.mesh.primitive_plane_add(size=diag * 40, location=(ctr.x, ctr.y, -0.02)); g = bpy.context.active_object
    gm = bpy.data.materials.new("sol"); gm.use_nodes = True; gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.84, 0.9, 1); gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    g.data.materials.append(gm)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.55, 0.7, 0.95, 1); bg.inputs[1].default_value = 0.9
    sun = bpy.data.lights.new("sun", "SUN"); sun.energy = 4.5; sun.angle = math.radians(2.5); so = bpy.data.objects.new("sun", sun); sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(52), 0, math.radians(-38))
    sc.render.engine = "CYCLES"; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.device = "CPU"
    sc.render.resolution_x, sc.render.resolution_y = res; sc.render.image_settings.file_format = "PNG"
    sc.view_settings.view_transform = "Filmic" if "Filmic" in [t.identifier for t in sc.view_settings.bl_rna.properties["view_transform"].enum_items] else "AgX"
    cam = bpy.data.cameras.new("c"); cam.lens = 50; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    views = views or [(-35, 18)]
    outs = []
    portrait = d.z > 1.6 * max(d.x, d.y)
    if portrait: sc.render.resolution_x, sc.render.resolution_y = res[1], res[0]
    cam.lens = 40
    for k, (az, el) in enumerate(views):
        a = math.radians(az); e = math.radians(el)
        if portrait: dist = max(d.z * 0.5 / math.tan(math.radians(24.2)), max(d.x, d.y) * 0.75 / math.tan(math.radians(18.6))) * 1.12
        else: dist = d.length / 2 * 3.0
        co.location = ctr + V((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
        co.rotation_euler = (ctr - co.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(PREVDIR, name + (f"_v{k}" if len(views) > 1 else "") + ".png"); sc.render.filepath = p
        bpy.ops.render.render(write_still=True); outs.append(p)
    return outs

reg = _reg

def split_faces(o, pred, name, hexc, key=None, smooth=None):
    """deplace les faces de `o` verifiant pred(centre, normale) vers une nouvelle piece (retourne-la ou None)"""
    bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update()
    sel = [f for f in bm.faces if pred(f.calc_center_median(), f.normal)]
    if not sel: bm.free(); return None
    b2 = bmesh.new(); vm = {}
    for f in sel:
        fv = []
        for v in f.verts:
            if v.index not in vm: vm[v.index] = b2.verts.new(v.co)
            fv.append(vm[v.index])
        try: b2.faces.new(fv)
        except ValueError: pass
    bmesh.ops.delete(bm, geom=sel, context="FACES"); bm.to_mesh(o.data); bm.free()
    k = o["key"] if key is None else key
    return reg(b2, name, hexc, k, o["smooth"] if smooth is None else smooth, None, recalc=False)
