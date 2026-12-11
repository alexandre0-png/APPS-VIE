"""Accessoires primitifs (pièces, potions, bottes, sablier, couronne...) au style cartoon semi-réaliste."""
import math, bpy, bmesh
from lib import *
import lib

GOLD = 'F7B82E'; GOLD_L = 'FFD866'; GOLD_D = 'C98A12'

def glass(col='FFFFFF', rough=.05, alpha=.22):
    return mat(col, rough=rough, alpha=alpha)

def gl(o, col='FFFFFF'):
    o.data.materials.clear(); o.data.materials.append(glass(col)); return o

def coin(loc, r=.5, tilt=(0, 0, 0), star_on=True):
    with grp(loc, tilt):
        cyl((0, 0, 0), r, r * .26, GOLD, rot=(90, 0, 0), metal=.85, rough=.28, bevel=r * .05)
        torus((0, -r * .02, 0), r * .86, r * .085, GOLD_L, rot=(90, 0, 0), metal=.85, rough=.25)
        if star_on: star((0, -r * .15, 0), r * .46, GOLD_D, depth=r * .12, metal=.8, rough=.35)

def coins_pile(loc, r=.45, n=7, spread=1.2, seed=3):
    """Tas de pièces posées à plat en couches, quelques-unes appuyées."""
    import random; rnd = random.Random(seed)
    for i in range(n):
        layer = 0 if i < n * .6 else 1
        a = rnd.uniform(0, 6.28); d = rnd.uniform(.1, 1) * spread * (1 - .55 * layer)
        coin((loc[0] + d * math.cos(a), loc[1] + d * math.sin(a) * .55 - .15, loc[2] + r * .14 + layer * r * .28),
             r, tilt=(-90 + rnd.uniform(-10, 10), rnd.uniform(-8, 8), rnd.uniform(0, 360)) if layer == 0 else (-90 + rnd.uniform(-25, 25), rnd.uniform(-15, 15), rnd.uniform(0, 360)), star_on=True)

def coin_stack(loc, r=.5, n=5):
    for i in range(n):
        with grp((loc[0] + (i % 2) * .03, loc[1], loc[2] + i * r * .26 + r * .13), (0, 0, i * 20)):
            cyl((0, 0, 0), r, r * .26, GOLD if i % 2 == 0 else GOLD_L, metal=.85, rough=.3, seg=40)
    with grp((loc[0], loc[1], loc[2] + n * r * .26 + .005)):
        torus((0, 0, 0), r * .72, r * .06, GOLD_D, metal=.8, rough=.35)

def sack(loc, s=1.0, col='B58A4F', rope='E8CF8A', tex='tissu'):
    with grp(loc, (0, 0, 0), s):
        sphere((0, 0, .95), .98, col, sc=(1, 1, .95), rough=.8)
        cyl((0, 0, 1.95), .42, .55, col, r2=.28, rough=.8)
        torus((0, 0, 2.1), .33, .08, rope, rough=.7)
        cone((.2, -.12, 2.1), .12, .55, rope, rot=(0, 20, 0), rough=.7)
        cone((-.2, -.12, 2.15), .12, .5, rope, rot=(0, -30, 0), rough=.7)
        cyl((0, 0, 2.35), .5, .3, col, r2=.62, rough=.8)
        coin((0, -.95, 1.0), .46, tilt=(0, 0, 0))

def plus_pts(a=1.0, t=.36):
    return [(-t, a), (t, a), (t, t), (a, t), (a, -t), (t, -t), (t, -a), (-t, -a), (-t, -t), (-a, -t), (-a, t), (-t, t)]

def plus_badge(loc, R=.5, col=GOLD, rim='FFFFFF'):
    cyl((loc[0], loc[1], loc[2]), R * 1.15, R * .3, 'E8941A', rot=(90, 0, 0), metal=.6, rough=.35, bevel=R * .05)
    torus((loc[0], loc[1] - R * .05, loc[2]), R * 1.1, R * .09, 'FFD866', rot=(90, 0, 0), metal=.8, rough=.3)
    poly(plus_pts(1, .34), R * .3, 'FFFFFF', (loc[0], loc[1] - R * .2, loc[2]), scale=R * .8, bevel=R * .06, rough=.4, emit=.8)

def flask(loc, s=1.0, liquid='F59A1A', coins=True, emit=.25, neck=True):
    with grp(loc, (0, 0, 0), s):
        sphere((0, 0, .95), .97, 'E8F4FF', rough=.05, alpha=.18)
        sphere((0, 0, .85), .8, liquid, sc=(1, 1, .93), emit=emit, rough=.2, alpha=.8)
        if neck:
            cyl((0, 0, 1.95), .3, .9, 'E8F4FF', r2=.34, rough=.05, alpha=.2)
            cyl((0, 0, 2.55), .32, .4, '8A5A2E', r2=.38, rough=.8)
            torus((0, 0, 2.05), .34, .05, 'F7B82E', metal=.8, rough=.3)
        if coins:
            for i, (x, z, t) in enumerate([(-.35, .95, 10), (.3, .6, -20), (.05, 1.2, 25), (-.25, .4, 40)]):
                coin((x, -.45, z), .3, tilt=(0, t, 0), star_on=False)

def clock(loc, r=.45, col='FFFFFF', rim='6B4C9A', rot=(0, 0, 0)):
    with grp(loc, rot):
        cyl((0, 0, 0), r, r * .3, col, rot=(90, 0, 0), rough=.3)
        torus((0, -r * .04, 0), r * .98, r * .1, rim, rot=(90, 0, 0), rough=.3)
        box((0, -r * .2, r * .22), (r * .12, r * .08, r * .5), '2A2A3A', bevel=r * .03)
        box((r * .17, -r * .2, 0), (r * .38, r * .08, r * .12), '2A2A3A', bevel=r * .03)
        sphere((0, -r * .2, 0), r * .1, 'E04040')

def hourglass(loc, s=1.0, sand='FF9A2E', frame='8A5A2E'):
    with grp(loc, (0, 0, 0), s):
        cyl((0, 0, 0), .9, .18, frame, tex='bois', rough=.7, seg=24)
        cyl((0, 0, 2.6), .9, .18, frame, tex='bois', rough=.7, seg=24)
        cone((0, 0, 1.95), .75, 1.2, 'EAF6FF', rot=(0, 0, 0), rough=.05, alpha=.25)
        cone((0, 0, .65), .75, 1.2, 'EAF6FF', rot=(180, 0, 0), rough=.05, alpha=.25)
        cone((0, 0, .35), .55, .7, sand, rot=(0, 0, 0), emit=.3)
        cyl((0, 0, 1.3), .08, .4, sand, emit=.3)
        cone((0, 0, 2.0), .5, .7, sand, rot=(180, 0, 0), emit=.3)
        for a in (0, 120, 240):
            x, y = .82 * math.cos(math.radians(a)), .82 * math.sin(math.radians(a))
            cyl((x, y, 1.3), .07, 2.5, frame, tex='bois', seg=12)

def bolt(loc, s=1.0, col='FFE23A', rot=(0, 0, 0), emit=1.2):
    pts = [(.15, 1.0), (-.55, -.05), (-.05, -.05), (-.25, -1.0), (.6, .15), (.08, .15)]
    poly(pts, .3 * s, col, loc, rot, s, bevel=.05 * s, emit=emit, rough=.3)

def arrow_up(loc, s=1.0, col='3ED45A', rot=(0, 0, 0)):
    pts = [(0, 1), (.8, .1), (.35, .1), (.35, -.9), (-.35, -.9), (-.35, .1), (-.8, .1)]
    poly(pts, .32 * s, col, loc, rot, s, bevel=.07 * s, rough=.35)

def crown(loc, s=1.0, col=GOLD, gem='E8344A', rot=(0, 0, 0)):
    with grp(loc, rot, s):
        pts = [(-1, 0), (1, 0), (1.05, .95), (.52, .45), (0, 1.15), (-.52, .45), (-1.05, .95)]
        poly(pts, .55, col, (0, 0, .1), bevel=.07, metal=.85, rough=.28)
        box((0, -.0, .05), (2.1, .6, .28), GOLD_L, bevel=.08, metal=.85, rough=.28)
        for x, c in ((-.55, '3A8EF0'), (0, gem), (.55, '3ED45A')):
            sphere((x, -.3, .06), .13, c, rough=.15, emit=.4)
        for x, z in ((-1.05, 1.05), (0, 1.27), (1.05, 1.05)):
            sphere((x, 0, z), .14, 'FFFFFF', rough=.2, emit=.5)

def heart(loc, s=1.0, col='F0384F', rot=(0, 0, 0), emit=.5):
    poly(heart_pts(1), .55 * s, col, loc, rot, s, bevel=.12 * s, rough=.25, emit=emit)

def arc(loc, R, r, a0, a1, col, head=True, rot=(0, 0, 0), **k):
    """Tube en arc dans le plan XZ (face -Y), de a0 à a1 degrés ; pointe de flèche en fin."""
    bm = bmesh.new(); n = 40; m = 12; ring = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        cx, cz = R * math.cos(a), R * math.sin(a); row = []
        for j in range(m):
            b = 2 * math.pi * j / m
            rr = r * (0.6 + 0.4 * i / n)
            row.append(bm.verts.new((cx + rr * math.cos(b) * math.cos(a), rr * math.sin(b), cz + rr * math.cos(b) * math.sin(a))))
        ring.append(row)
    for i in range(n):
        for j in range(m):
            bm.faces.new((ring[i][j], ring[i + 1][j], ring[i + 1][(j + 1) % m], ring[i][(j + 1) % m]))
    o = lib._o('arc', bm); o.location = loc; o.rotation_euler = [math.radians(a) for a in rot]
    lib._fin(o, mat(col, **k))
    if head:
        a = math.radians(a1); sgn = 1 if a1 > a0 else -1
        tx, tz = -math.sin(a) * sgn, math.cos(a) * sgn
        ang = math.degrees(math.atan2(tz, tx))
        with grp(loc, rot):
            cone((R * math.cos(a), 0, R * math.sin(a)), r * 2.2, r * 4, col, rot=(0, 90 - ang, 0), **k)

def sneaker(loc, s=1.0, col='39C6F0', rot=(0, 0, 0)):
    with grp(loc, rot, s):
        box((0, 0, .22), (3.3, 1.25, .42), 'FFFFFF', bevel=.2, rough=.5)                  # semelle
        sphere((-.95, 0, .95), 1.0, col, sc=(.95, .62, .78), rough=.5)                   # talon
        sphere((.1, 0, .72), 1.0, col, sc=(1.25, .6, .55), rough=.5)                      # cou-de-pied
        sphere((1.05, 0, .62), 1.0, 'FFFFFF', sc=(.8, .58, .5), rough=.5)                # bout
        sphere((-.95, 0, 1.5), 1.0, '1E3A5A', sc=(.62, .5, .2), rough=.6)                # ouverture
        torus((-.95, 0, 1.45), .6, .12, 'FFFFFF', rot=(0, 0, 0), rough=.5)
        box((-.35, 0, 1.25), (.45, .5, .9), '8FE3FF', rot=(0, 28, 0), bevel=.1, rough=.5)  # languette
        for i in range(3):
            box((.05 + i * .3, 0, .98 - i * .1), (.14, .75, .1), 'FFFFFF', rot=(0, -22, 0), bevel=.04)
        poly([(-1.1, .1), (.3, .45), (1.0, .5), (.2, .25), (-.8, -.2)], .06, 'FFD23A', (0, -.55, .45), bevel=.0, rough=.4)
        for sy in (-1,):
            for k, (dz, ln, a) in enumerate(((0, 1.1, 25), (.3, 1.0, 40), (.6, .85, 55))):
                sphere((-1.75 - k * .05, sy * .62, 1.2 + dz), 1.0, 'FFFFFF', sc=(ln * .45, .08, .17), rot=(0, -a, 0), rough=.4)

def speed_lines(x, z, n=4, L=1.6, col='FFFFFF', y=-.3, gap=.38):
    for i in range(n):
        box((x - (i % 2) * .3, y, z + (i - (n - 1) / 2) * gap), (L * (1 - .15 * (i % 2)), .06, .09), col, bevel=.03, emit=1.8, rough=.4)

def shell(loc, r=1.0, part='bottom', rot=(0, 0, 0), tex='oeuf_r1', col='FFFFFF', cut=.2, teeth=.22, sc=(1, 1, 1.2)):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=72, v_segments=40, radius=r)
    clamped = set()
    for v in bm.verts:
        a = math.atan2(v.co.y, v.co.x); zig = abs(((a / (2 * math.pi) * 9) % 1) * 2 - 1)
        lim = r * cut + r * teeth * zig
        if part == 'bottom' and v.co.z > lim: v.co.z = lim; clamped.add(v)
        if part == 'top' and v.co.z < lim: v.co.z = lim; clamped.add(v)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v in clamped for v in f.verts)], context='FACES')
    o = lib._o('shell', bm); o.location = loc; o.scale = sc; o.rotation_euler = [math.radians(a) for a in rot]
    for pp in o.data.polygons: pp.use_smooth = True
    sol = o.modifiers.new('s', 'SOLIDIFY'); sol.thickness = -.07 * r; sol.offset = -1
    o.data.materials.append(mat(col, tex=tex, rough=.5)); o.data.materials.append(mat('FFE9B0', rough=.6))
    return lib._parent(o)

def cloud(loc, s=1.0, col='FFFFFF'):
    with grp(loc, (0, 0, 0), s):
        for x, z, r in ((-1.2, 0, .8), (-.4, .5, 1.0), (.5, .55, 1.05), (1.3, .05, .8), (0, 0, 1.0)):
            sphere((x, 0, z), r, col, sc=(1, .8, .9), rough=.9)

def nest(loc, s=1.0):
    with grp(loc, (0, 0, 0), s):
        torus((0, 0, .22), .85, .26, 'D9B060', rough=.9)
        torus((0, 0, .38), .68, .2, 'C09A48', rough=.9)
        cyl((0, 0, .2), .72, .14, '9A7A34', rough=.9)
        import random; rnd = random.Random(7)
        for i in range(10):
            a = rnd.uniform(0, 360); cyl((.8 * math.cos(math.radians(a)), .8 * math.sin(math.radians(a)), .5), .035, .6, 'E8C878', rot=(rnd.uniform(60, 120), rnd.uniform(-30, 30), a), rough=.9, seg=8)

def pet(name, loc=(0, 0, 0), rot=(0, 0, 0), h=1.4, bestiaire=True):
    return fbx(f'pets_v2/bestiaire/{name}.fbx', loc, rot, height=h)

def gift_crate(loc, s=1.0):
    with grp(loc, (0, 0, 0), s):
        box((0, 0, .6), (2.0, 1.5, 1.2), 'B27C3E', tex='bois', rough=.8, bevel=.06)
        for x in (-.85, .85):
            box((x, 0, .6), (.14, 1.56, 1.26), '6E4C2E', tex='bois', rough=.8, bevel=.03)
        box((0, 0, 1.2), (2.15, 1.65, .14), '6E4C2E', tex='bois', rough=.8, bevel=.03)

def chest(loc, s=1.0, body='5E3A8C', trim=GOLD, lid_open=105, glow='FFE08A'):
    """Coffre ouvert : corps, bandes, couvercle basculé vers l'arrière, lueur à l'intérieur."""
    with grp(loc, (0, 0, 0), s):
        box((0, 0, .6), (2.8, 1.7, 1.2), body, rough=.55, bevel=.08)
        for x in (-1.1, 1.1):
            box((x, 0, .6), (.22, 1.76, 1.26), trim, metal=.85, rough=.3, bevel=.04)
        box((0, 0, 1.15), (2.9, 1.8, .16), trim, metal=.85, rough=.3, bevel=.04)
        box((0, 0, 1.2), (2.3, 1.3, .06), glow, emit=3.0, bevel=0)
        with grp((0, .88, 1.22), (-lid_open, 0, 0)):
            box((0, -.85, 0), (2.8, 1.7, .22), body, rough=.55, bevel=.06)
            box((0, -.85, .1), (2.8, 1.2, .22), body, rough=.55, bevel=.1)
            for x in (-1.1, 1.1): box((x, -.85, .05), (.22, 1.76, .3), trim, metal=.85, rough=.3, bevel=.04)
        box((0, -.9, 1.0), (.42, .1, .5), trim, metal=.85, rough=.3, bevel=.04)

def ticket(loc, size=(2.4, 1.2), col='E64545', rot=(0, 0, 0), stub='FFF2D0'):
    with grp(loc, rot):
        box((0, 0, 0), (size[0], .16, size[1]), stub, bevel=.09, rough=.5)
        box((-size[0] * .36, -.09, 0), (size[0] * .24, .04, size[1] * .94), col, bevel=.02, rough=.5)
        box((-size[0] * .22, -.09, 0), (.04, .03, size[1] * .9), 'B03030', bevel=0)
        for z in (-.36, -.12, .12, .36):
            box((size[0] * .26, -.09, z * size[1]), (size[0] * .3, .03, size[1] * .07), col, bevel=0)

def shield_pts(w=1.0):
    return [(-w, 1), (w, 1), (w, .1), (.62 * w, -.55), (0, -1.1), (-.62 * w, -.55), (-w, .1)]

def sword(loc, s=1.0, rot=(0, 0, 0), col='E8EEF5'):
    with grp(loc, rot, s):
        cyl((0, 0, .1), .09, 1.6, col, metal=.9, rough=.25, seg=12)
        cone((0, 0, .95), .09, .3, col, metal=.9, rough=.25, seg=12)
        box((0, 0, -.7), (.7, .12, .14), GOLD, metal=.8, rough=.3, bevel=.04)
        cyl((0, 0, -1.0), .08, .5, '6E4C2E', rough=.7, seg=12)

def banner(loc, s=1.0, col='7A3FD0', rot=(0, 0, 0)):
    with grp(loc, rot, s):
        pts = [(-1.0, 1.4), (1.0, 1.4), (1.0, -1.3), (0, -.7), (-1.0, -1.3)]
        poly(pts, .16, col, (0, 0, 0), bevel=.05, rough=.5, tex='tissu')
        pts2 = [(-1.0 * .9, 1.4 * .93), (.9, 1.4 * .93), (.9, -1.15), (0, -.55), (-.9, -1.15)]
        poly(pts2, .02, col, (0, -.1, 0), bevel=0, rough=.5)
        cyl((0, 0, 1.5), .09, 2.4, GOLD, rot=(0, 90, 0), metal=.85, rough=.3, seg=16)
        for x in (-1.2, 1.2): sphere((x, 0, 1.5), .16, GOLD, metal=.85, rough=.3)
        # galon doré
        for x in (-.95, .95): box((x, -.09, .05), (.1, .04, 2.6), GOLD, bevel=.01, metal=.8, rough=.3)

def steps(loc, n=10, w=.42, hstep=.2, depth=1.2, col='4AA3FF', glow='9FE0FF', rot=(0, 0, 0), s=1.0):
    with grp(loc, rot, s):
        for i in range(n):
            h = hstep * (i + 1)
            box((i * w - n * w / 2 + w / 2, 0, h / 2), (w * .96, depth, h), col, bevel=.04, rough=.35)
            box((i * w - n * w / 2 + w / 2, -depth / 2 - .01, h - .02), (w * .94, .04, .06), glow, bevel=.0, emit=2.5)

def conveyor(loc, L=4.0, s=1.0, base='E8A91F', belt='3A3A44', rot=(0, 0, 0)):
    with grp(loc, rot, s):
        box((0, 0, .3), (L, 1.5, .5), base, bevel=.08, rough=.4, metal=.3)
        box((0, 0, .62), (L - .2, 1.2, .14), belt, bevel=.03, rough=.7)
        for x in (-L / 2 + .15, L / 2 - .15):
            cyl((x, 0, .55), .35, 1.3, base, rot=(90, 0, 0), metal=.5, rough=.35)
        for i in range(8):
            box((-L / 2 + .6 + i * (L - 1.0) / 7, 0, .7), (.07, 1.1, .04), 'FFE26A', emit=.8, bevel=0)
        for sgn in (-1, 1): box((0, sgn * .72, .55), (L, .12, .22), '6E4C2E', bevel=.04, tex='bois')
