"""Bibliothèque de rendu des images de publication (Chipe-Œufs). Blender headless (bpy)."""
import bpy, bmesh, os, math, random
from mathutils import Vector, Euler
from bpy_extras.object_utils import world_to_camera_view

BL = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
TEX = [os.path.join(BL, 'textures'), os.path.join(BL, 'eggs', 'textures')]
_stack = []
_mats = {}
_texi = {}

def lin(h):
    h = h.lstrip('#')
    return [(int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)]

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _stack.clear(); _mats.clear()

def findtex(k):
    for d in TEX:
        p = os.path.join(d, k + '.png')
        if os.path.exists(p):
            if p not in _texi: _texi[p] = None
            return p

def mat(col='CCCCCC', rough=.45, metal=0., emit=0., tex=None, alpha=None, tile=1.0, spec=.5):
    key = (col, rough, metal, emit, tex, alpha, tile)
    if key in _mats and _mats[key].name in bpy.data.materials: return _mats[key]
    m = bpy.data.materials.new('m'); m.use_nodes = True; nt = m.node_tree; bs = nt.nodes['Principled BSDF']
    bs.inputs['Roughness'].default_value = rough; bs.inputs['Metallic'].default_value = metal
    c = lin(col) + [1]
    tp = findtex(tex) if tex else None
    if tp:
        ti = nt.nodes.new('ShaderNodeTexImage'); ti.image = bpy.data.images.load(tp)
        mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
        mx.inputs[7].default_value = c; nt.links.new(ti.outputs[0], mx.inputs[6]); nt.links.new(mx.outputs[2], bs.inputs['Base Color'])
    else:
        bs.inputs['Base Color'].default_value = c
    if emit:
        bs.inputs['Emission Color'].default_value = c; bs.inputs['Emission Strength'].default_value = emit
    if alpha is not None: bs.inputs['Alpha'].default_value = alpha
    _mats[key] = m
    return m

def _parent(o):
    if _stack: o.parent = _stack[-1]
    return o

class grp:
    """Groupe transformable : with grp(loc, rot_deg, scale): ... """
    def __init__(s, loc=(0, 0, 0), rot=(0, 0, 0), scale=1):
        e = bpy.data.objects.new('g', None); bpy.context.collection.objects.link(e)
        e.location = loc; e.rotation_euler = [math.radians(a) for a in rot]
        e.scale = (scale,) * 3 if isinstance(scale, (int, float)) else scale
        _parent(e); s.e = e
    def __enter__(s): _stack.append(s.e); return s.e
    def __exit__(s, *a): _stack.pop()

def _fin(o, m, smooth=True, bevel=0):
    o.data.materials.append(m)
    if smooth:
        for p in o.data.polygons: p.use_smooth = True
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 3; b.limit_method = 'ANGLE'
    return _parent(o)

def _o(name, bm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o

def sphere(loc, r, col, sc=(1, 1, 1), rot=(0, 0, 0), **k):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=r)
    o = _o('sph', bm); o.location = loc; o.scale = sc; o.rotation_euler = [math.radians(a) for a in rot]
    return _fin(o, mat(col, **k))

def cyl(loc, r, h, col, rot=(0, 0, 0), r2=None, seg=32, bevel=0.0, **k):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=(r if r2 is None else r2), depth=h)
    for f in bm.faces:
        f.smooth = abs(f.normal.z) < .95 if r2 is None else len(f.verts) == 4
    for e in bm.edges:
        if len(e.link_faces) == 2 and e.link_faces[0].smooth != e.link_faces[1].smooth: e.smooth = False
    o = _o('cyl', bm); o.location = loc; o.rotation_euler = [math.radians(a) for a in rot]
    o.data.materials.append(mat(col, **k))
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 3; b.limit_method = 'ANGLE'
    return _parent(o)

def cone(loc, r, h, col, rot=(0, 0, 0), seg=24, **k):
    return cyl(loc, r, h, col, rot, r2=0.0, seg=seg, **k)

def torus(loc, R, r, col, rot=(0, 0, 0), **k):
    bm = bmesh.new(); n, m = 48, 16
    vs = []
    for i in range(n):
        a = 2 * math.pi * i / n; row = []
        for j in range(m):
            b = 2 * math.pi * j / m
            row.append(bm.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b))))
        vs.append(row)
    for i in range(n):
        for j in range(m):
            bm.faces.new((vs[i][j], vs[(i + 1) % n][j], vs[(i + 1) % n][(j + 1) % m], vs[i][(j + 1) % m]))
    o = _o('tor', bm); o.location = loc; o.rotation_euler = [math.radians(a) for a in rot]
    return _fin(o, mat(col, **k))

def box(loc, size, col, rot=(0, 0, 0), bevel=0.06, **k):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    o = _o('box', bm); o.location = loc; o.scale = size; o.rotation_euler = [math.radians(a) for a in rot]
    # bevel en espace objet corrigé via échelle : on applique l'échelle
    me = o.data; 
    for v in me.vertices: v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
    o.scale = (1, 1, 1)
    return _fin(o, mat(col, **k), smooth=False, bevel=bevel)

def poly(pts, depth, col, loc=(0, 0, 0), rot=(0, 0, 0), scale=1, bevel=0.06, **k):
    """Forme 2D (plan XZ, face vers -Y) extrudée."""
    bm = bmesh.new(); vs = [bm.verts.new((x, 0, z)) for x, z in pts]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    vv = [e for e in r['geom'] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, depth, 0), verts=vv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.translate(bm, vec=(0, -depth / 2, 0), verts=list(bm.verts))
    o = _o('poly', bm); o.location = loc; o.rotation_euler = [math.radians(a) for a in rot]
    o.scale = (scale,) * 3
    return _fin(o, mat(col, **k), smooth=False, bevel=bevel)

def star_pts(R=1.0, r=0.45, n=5):
    return [((R if i % 2 == 0 else r) * math.sin(math.pi * i / n), (R if i % 2 == 0 else r) * math.cos(math.pi * i / n)) for i in range(2 * n)]

def heart_pts(s=1.0):
    pts = []
    for i in range(40):
        t = 2 * math.pi * i / 40
        pts.append((s * 16 * math.sin(t) ** 3 / 17, s * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 17))
    return pts

def star(loc, R, col, depth=None, rot=(0, 0, 0), **k):
    return poly(star_pts(1, .48), depth or R * .35, col, loc, rot, R, bevel=R * .06, **k)

def sparkle(loc, R, col='FFF4B0', rot=(0, 0, 0)):
    pts = [(0, 1), (.18, .18), (1, 0), (.18, -.18), (0, -1), (-.18, -.18), (-1, 0), (-.18, .18)]
    return poly(pts, R * .08, col, loc, rot, R, bevel=0.0, emit=3.0, rough=.4)

def sparkles(cx, cz, rad, n=6, R=.22, seed=1, y=-.2, col='FFF4B0'):
    rnd = random.Random(seed)
    for i in range(n):
        a = rnd.uniform(0, 6.28); d = rnd.uniform(.7, 1.0) * rad
        sparkle((cx + d * math.cos(a), y, cz + d * math.sin(a) * .9), R * rnd.uniform(.6, 1.2), col)

def fbx(rel, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0, tint=None, tex_override=None, height=None, emit_all=0):
    path = rel if os.path.isabs(rel) else os.path.join(BL, rel)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    for o in meshes:
        p = o.name.split('__'); h = p[1][:6] if len(p) > 1 else 'CCCCCC'; kk = p[2].split('.')[0] if len(p) > 2 else None
        if tint and kk != 'oeuf' and False: pass
        if tint:
            try:
                a = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]; b = [int(tint[i:i + 2], 16) / 255 for i in (0, 2, 4)]
                h = ''.join('%02X' % int(min(1, x * y * 1.0) * 255) for x, y in zip(a, b))
            except Exception: pass
        nm = p[0].split('.')[0]
        em = 1.5 if nm in ('Yeux', 'Lueur', 'Aureole') else (emit_all or 0)
        tx = tex_override or kk
        o.data.materials.clear(); o.data.materials.append(mat(h, rough=.55, tex=tx, emit=em))
        if nm in ('Yeux',): pass
    w = bpy.data.objects.new('fbx', None); bpy.context.collection.objects.link(w)
    for o in new:
        if o.parent is None: o.parent = w
    bpy.context.view_layer.update()
    if height:
        lo, hi = bounds([w]); scale = height / max(1e-3, hi.z - lo.z)
    w.location = loc; w.rotation_euler = [math.radians(a) for a in rot]; w.scale = (scale,) * 3
    _parent(w)
    return w

def bounds(objs=None):
    bpy.context.view_layer.update()
    pts = []
    def walk(o):
        if o.type == 'MESH' and not o.get('nofit') and not o.is_shadow_catcher:
            pts.extend(o.matrix_world @ Vector(c) for c in o.bound_box)
        for c in o.children: walk(c)
    for o in (objs or [o for o in bpy.data.objects if o.parent is None]): walk(o)
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi

def lights(key=4.0, rim=(1.0, .85, .7), rim_e=250):
    s = bpy.context.scene
    sun = bpy.data.lights.new('k', 'SUN'); sun.energy = key; sun.angle = math.radians(12); sun.color = (1, .96, .9)
    o = bpy.data.objects.new('k', sun); bpy.context.collection.objects.link(o); o.rotation_euler = (math.radians(50), math.radians(8), math.radians(-35))
    f = bpy.data.lights.new('f', 'AREA'); f.energy = 400; f.size = 12; f.color = (.8, .88, 1)
    o = bpy.data.objects.new('f', f); bpy.context.collection.objects.link(o); o.location = (9, -9, 6); o.rotation_euler = (math.radians(65), 0, math.radians(45))
    r = bpy.data.lights.new('r', 'AREA'); r.energy = rim_e; r.size = 8; r.color = rim
    o = bpy.data.objects.new('r', r); bpy.context.collection.objects.link(o); o.location = (-4, 9, 7); o.rotation_euler = (math.radians(-125), 0, math.radians(-15))

def world(col=(.75, .8, .9), strength=.9, gradient=None):
    """gradient = [(pos, hex), ...] de l'horizon (0) au zénith (1)."""
    w = bpy.data.worlds.new('w'); w.use_nodes = True; nt = w.node_tree; bg = nt.nodes['Background']
    if gradient:
        tc = nt.nodes.new('ShaderNodeTexCoord'); sep = nt.nodes.new('ShaderNodeSeparateXYZ'); ramp = nt.nodes.new('ShaderNodeValToRGB')
        nt.links.new(tc.outputs['Generated'], sep.inputs[0]); nt.links.new(sep.outputs['Z'], ramp.inputs[0])
        cr = ramp.color_ramp
        cr.elements[0].position = gradient[0][0]; cr.elements[0].color = lin(gradient[0][1]) + [1]
        cr.elements[1].position = gradient[-1][0]; cr.elements[1].color = lin(gradient[-1][1]) + [1]
        for p, c in gradient[1:-1]:
            e = cr.elements.new(p); e.color = lin(c) + [1]
        nt.links.new(ramp.outputs[0], bg.inputs[0])
    else:
        bg.inputs[0].default_value = (*[c ** 2.2 for c in col], 1)
    bg.inputs[1].default_value = strength
    bpy.context.scene.world = w

def setup_render(w, h, samples=32, transparent=True):
    s = bpy.context.scene
    s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = samples
    s.cycles.use_denoising = True
    try: s.cycles.denoiser = 'OPENIMAGEDENOISE'
    except Exception: pass
    s.cycles.max_bounces = 6; s.cycles.glossy_bounces = 3; s.cycles.transmission_bounces = 4
    s.render.film_transparent = transparent
    s.render.resolution_x = w; s.render.resolution_y = h; s.render.resolution_percentage = 100
    s.render.image_settings.file_format = 'PNG'; s.render.image_settings.color_mode = 'RGBA' if transparent else 'RGB'
    s.view_settings.view_transform = 'Standard'
    s.cycles.use_adaptive_sampling = True
    if os.environ.get('THREADS'): s.render.threads_mode = 'FIXED'; s.render.threads = int(os.environ['THREADS'])

def shadow_floor(size=40, z=None):
    lo, hi = bounds()
    bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    o = _o('floor', bm); o.location = (0, 0, lo.z if z is None else z); o.is_shadow_catcher = True; o['nofit'] = 1
    o.parent = None
    return o

def fit_camera(dirv=(-.3, -1, .45), fill=.74, lens=80, target=None, up_bias=0.0):
    s = bpy.context.scene; rw, rh = s.render.resolution_x, s.render.resolution_y
    lo, hi = bounds(); ctr = (lo + hi) / 2 if target is None else Vector(target)
    corners = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
    cam = bpy.data.cameras.new('c'); cam.lens = lens; cam.sensor_width = 36; cam.clip_end = 2000
    co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co); s.camera = co
    d = Vector(dirv).normalized(); D = (hi - lo).length * 2.2
    mx = max(rw, rh)
    for _ in range(14):
        co.location = ctr + d * D; co.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        bpy.context.view_layer.update()
        ps = [world_to_camera_view(s, co, c) for c in corners]
        x0, x1 = min(p.x for p in ps), max(p.x for p in ps); y0, y1 = min(p.y for p in ps), max(p.y for p in ps)
        ext = max((x1 - x0) * rw, (y1 - y0) * rh) / mx
        D *= ext / fill
        cam.shift_x += ((x0 + x1) / 2 - .5) * rw / mx; cam.shift_y += ((y0 + y1) / 2 - .5 - up_bias) * rh / mx
    return co

def render(path):
    s = bpy.context.scene; s.render.filepath = path; bpy.ops.render.render(write_still=True)

def egg(model, loc=(0, 0, 0), h=2.3, tint=None, rot=(0, 0, 0)):
    return fbx(f'eggs/oeuf_r{model}.fbx', loc, rot, height=h, tint=tint)

def ground(size=300, col='6FBF58', tex='herbe', tile=8.0, z=0.0, rough=.9):
    bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops: l[uv].uv = (l.vert.co.x / tile, l.vert.co.y / tile)
    o = _o('ground', bm); o.location = (0, 0, z); o.data.materials.append(mat(col, tex=tex, rough=rough)); o['nofit'] = 1
    return o

def dof(co, focus, fstop=2.8):
    co.data.dof.use_dof = True; co.data.dof.focus_distance = focus; co.data.dof.aperture_fstop = fstop

def look_cam(loc, target, lens=35, shift=(0, 0)):
    s = bpy.context.scene
    cam = bpy.data.cameras.new('c'); cam.lens = lens; cam.sensor_width = 36; cam.clip_end = 3000; cam.shift_x, cam.shift_y = shift
    co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co); s.camera = co
    co.location = loc; co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    return co

def sun_at(az=-35, el=35, energy=4.0, col=(1, .93, .8), angle=6):
    sun = bpy.data.lights.new('sun', 'SUN'); sun.energy = energy; sun.angle = math.radians(angle); sun.color = col
    o = bpy.data.objects.new('sun', sun); bpy.context.collection.objects.link(o)
    o.rotation_euler = (math.radians(90 - el), 0, math.radians(az)); return o
