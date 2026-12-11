# Icones UI 3D (rendues en PNG 256 par render_icons.py) : tailles, mutations, statuts de combat. Neon = Lueur / Aureole / Yeux.
import sys
from cfx import *
ONLY = sys.argv[1:]
SUB = "ui"
def plate(R=1.5):
    C("Socle", "C4B494", (0, 0, -.1), R, .2, "terre", v=24); C("Socle", "96622C", (0, 0, -.22), R * 1.04, .12, "bois", v=24)
def chick(sc=1.0, x=0, y=0, body="FFD23F", belly="FFF0A0", eye="1A1A1E", beak="F0A030", k="fourrure", name="Cuerpo"):
    r = .5 * sc; z = r
    ell(name, body, k, (x, y, z), (r, r * .95, r * .9)); ell("Ventre", belly, k, (x, y - r * .3, z - r * .1), (r * .7, r * .6, r * .7))
    ell("Tete", body, k, (x, y - r * .25, z + r * .85), (r * .62, r * .58, r * .55))
    spike("Pico", beak, None, (x, y - r * .75, z + r * .85), (x, y - r * 1.1, z + r * .8), r * .13)
    for sx in (-1, 1):
        ell("Yeux", eye, None, (x + sx * r * .27, y - r * .7, z + r * .97), (r * .09, r * .05, r * .11))
        ell("Ala", darken(body, .85), k, (x + sx * r * .92, y + r * .05, z - r * .05), (r * .15, r * .4, r * .45), rot=(0, 0, sx * -.15))
        ell("Pata", beak, None, (x + sx * r * .3, y - r * .15, r * .05), (r * .16, r * .25, r * .06))
    spike("Cresta", body, k, (x, y - r * .2, z + r * 1.3), (x + r * .08, y - r * .15, z + r * 1.65), r * .12)
def taille(name, sc):
    new(); plate(1.5)
    # regle graduee derriere le poussin : mat + 6 graduations or
    B("Regla", "C4B494", (-1.15, .55, 1.5), (.2, .12, 3.0), "bois")
    for i in range(7): B("Marca", "FFCD46" if i % 2 == 0 else "E8B923", (-1.15, .43, .2 + i * .44), (.34 if i % 2 == 0 else .26, .08, .08), "metal")
    chick(sc, x=.1, y=0)
    return fin("ui_taille_" + name, 3.2, SUB)
def mut_dore():
    new(); plate(1.3); chick(1.5, body="FFCD46", belly="FFE680", beak="E8A020", k=None)
    for i, (x, z, s) in enumerate([(-.9, 1.4, .2), (.9, 1.7, .25), (.6, .5, .16), (-.6, 2.1, .15), (0, 2.5, .2)]):
        ell("Lueur", "FFE680", None, (x, -.2, z), (s, s * .2, s * .2), seg=8, rings=5); ell("Lueur", "FFE680", None, (x, -.2, z), (s * .2, s * .2, s), seg=8, rings=5)
    ring("Aureole", "FFCD46", (0, 0, 1.9), .9, .035, rot=(.2, 0, 0))
    return fin("ui_mutation_dore", 3.0, SUB)
def mut_neon():
    new(); plate(1.3); chick(1.5, body="22223A", belly="3A3A5A", eye="40F0FF", k=None)
    ring("Aureole", "40F0FF", (0, 0, .85), .95, .05); ring("Aureole", "FF40E0", (0, 0, 1.55), .8, .045); ring("Aureole", "8A6AFF", (0, 0, 2.2), .55, .04)
    for sx in (-1, 1): ell("Lueur", "40F0FF", None, (sx * .5, -.5, .8), (.05, .05, .5), rot=(0, sx * .2, 0)); ell("Lueur", "FF40E0", None, (sx * .78, 0, 1.0), (.05, .05, .4))
    for i in range(6): t = i / 6 * 6.283; ell("Lueur", ["40F0FF", "FF40E0"][i % 2], None, (math.cos(t) * 1.1, math.sin(t) * 1.1, .4 + i * .3), (.07, .07, .07), seg=8, rings=5)
    return fin("ui_mutation_neon", 3.0, SUB)
def mut_arc():
    new(); plate(1.4)
    cols = ["E03030", "F08A30", "FFD23F", "5CB256", "4FA3D8", "8A5AD0"]
    for i, c in enumerate(cols): ring("Arco", c, (0, .6, .15), 1.45 - i * .13, .06, rot=(1.5708, 0, 0))
    # poussin a bandes arc-en-ciel : disques empiles
    r = .75
    for i, c in enumerate(cols):
        z = .16 + i * .26; rr = r * math.sqrt(max(.06, 1 - ((z - .75) / .85) ** 2)); C("Banda", c, (0, -.1, z), rr, .27, None, v=20)
    ell("Tete", "FFD23F", "fourrure", (0, -.25, 1.85), (.46, .43, .42)); spike("Pico", "F0A030", None, (0, -.65, 1.85), (0, -.95, 1.8), .09)
    for sx in (-1, 1): ell("Yeux", "1A1A1E", None, (sx * .2, -.62, 1.95), (.06, .04, .08))
    return fin("ui_mutation_arc_en_ciel", 3.0, SUB)
def mut_alien():
    new(); plate(1.3)
    g = "7AE05A"; g2 = "B8F0A0"
    ell("Cuerpo", g, "ecailles", (0, 0, .6), (.5, .45, .55)); ell("Ventre", g2, "ecailles", (0, -.2, .55), (.34, .3, .4))
    ell("Tete", g, "ecailles", (0, -.1, 1.55), (.78, .6, .66))
    for sx in (-1, 1):
        ell("Yeux", "1A0A30", None, (sx * .36, -.58, 1.58), (.24, .1, .34), rot=(0, sx * .5, 0)); ell("Lueur", "C070FF", None, (sx * .4, -.66, 1.68), (.05, .02, .07))
        seg((sx * .3, 0, 2.05), (sx * .55, 0, 2.6), .1, .07, g, None, "Antena"); ell("Lueur", "FF40E0", None, (sx * .56, 0, 2.66), (.13, .13, .13), seg=10, rings=6)
        seg((sx * .45, -.1, .95), (sx * .8, -.4, .6), .16, .12, g, "ecailles", "Brazo"); ell("Mano", g, None, (sx * .82, -.43, .55), (.12, .1, .12))
        ell("Pie", g, "ecailles", (sx * .22, -.12, .06), (.2, .3, .07))
    ell("Boca", "1A0A30", None, (0, -.66, 1.2), (.1, .03, .03))
    ring("Aureole", "9CFF6A", (0, 0, .02), 1.0, .035)
    return fin("ui_mutation_alien", 3.0, SUB)

def mut_celeste():
    """Mutation Celeste : poussin bleu-blanc, ailes d'ange, halo or, etoiles (Lueur) et Aureole en neon."""
    new(); plate(1.3); GOLD, WHITE, BLUE = "FFD770", "FFFFFF", "5AA8FF"
    chick(1.5, body="BFDCFF", belly="FFFFFF", beak="FFCD46", k=None)
    for sx in (-1, 1):
        for j, (ang, L) in enumerate([(1.0, .62), (.65, .72), (.3, .62)]):
            d = V(sx * math.cos(ang), 0, math.sin(ang)); cc = V(sx * .62, .3, .95) + d * (L / 2)
            ell("Ala", WHITE if j != 1 else "E4F0FF", None, tuple(cc), (L / 2, .07, .14), rot=(0, -sx * ang, 0))
    ring("Aureole", GOLD, (0, -.28, 2.15), .42, .045, rot=(.2, 0, 0))
    cols = [GOLD, WHITE, BLUE]
    for i, (x, z, s) in enumerate([(-1.0, 1.9, .24), (1.0, 2.1, .2), (.8, .5, .16), (-.75, .45, .14), (0, 2.75, .2), (-.3, 2.5, .1), (.45, 2.55, .1)]):
        poly("Lueur", cols[i % 3], None, star_pts(4, s, s * .32), .05, (x, -.45, z), (1.5708, 0, 0), .008)
    for c in cols: join_col("Lueur", c)
    ring("Aureole", BLUE, (0, 0, .03), 1.15, .035)
    return fin("ui_mutation_celeste", 3.0, SUB)

# ----- statuts : pastille (piece de monnaie debout) + emblème
def coin(c, rim="F5EBD7"):
    C("Pastilla", c, (0, 0, 0), 1.0, .3, None, v=28, rot=(1.5708, 0, 0)); ring("Borde", rim, (0, -.12, 0), .97, .09, rot=(1.5708, 0, 0))
def stat(name, c, build):
    new(); coin(c); build(); return fin("ui_statut_" + name, 2.2, SUB)
def circ(R, n=24, a0=0, a1=6.283): return [(R * math.cos(a0 + (a1 - a0) * i / n), R * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n)]
def front(): return (1.5708, 0, 0)
def emb(n, h, pts, th=.12, y=-.25, k=None, bevel=.02): return poly(n, h, k, pts, th, (0, y, 0), front(), bevel)
def b_stun():
    ring("Aureole", "FFE680", (0, -.2, -.1), .62, .035, rot=(1.5708, 0, 0))
    for i in range(3):
        t = 1.57 + i * 2.094; x, z = .6 * math.cos(t), .6 * math.sin(t) - .1
        p = poly("Lueur", "FFE680", None, star_pts(5, .3, .13), .1, (x, -.27, z), front(), .015)
    emb("Spiral", "FFB020", circ(.14, 14), .1, -.27)
def b_guard():
    pts = [(-.55, .55), (0, .66), (.55, .55), (.55, -.05), (.4, -.4), (0, -.7), (-.4, -.4), (-.55, -.05)]
    emb("Escudo", "C8CCD6", [(x * 1.08, z * 1.08) for x, z in pts], .1, -.2, "metal"); emb("Escudo", "4FA3D8", pts, .1, -.27)
    emb("Escudo", "F5EBD7", [(-.06, .5), (.06, .5), (.06, -.5), (-.06, -.5)], .06, -.34); emb("Escudo", "F5EBD7", [(-.4, .12), (.4, .12), (.4, .0), (-.4, .0)], .06, -.34)
def b_focus():
    for R, c in ((.72, "FF9640"), (.46, "C8323C")): ring("Aureole", c, (0, -.22, 0), R, .06, rot=(1.5708, 0, 0))
    ell("Lueur", "FFD23F", None, (0, -.24, 0), (.13, .08, .13))
    for a in (0, 1.5708, 3.1416, 4.7124):
        poly("Mira", "F5EBD7", None, [(-.06, .36), (.06, .36), (.06, .9), (-.06, .9)], .08, (0, -.27, 0), front(), .01)
        bpy.context.active_object.data.transform(__import__("mathutils").Matrix.Rotation(a, 4, "Y")); bpy.context.active_object.data.update()
def b_freeze():
    for a in (0, 1.0472, 2.0944):
        poly("Hielo", "BFE8FF", None, [(-.08, -.78), (.08, -.78), (.08, .78), (-.08, .78)], .1, (0, -.25, 0), (1.5708, 0, 0), .015)
        o = bpy.context.active_object; o.rotation_euler = (0, 0, 0)
        o.data.transform(__import__("mathutils").Matrix.Rotation(a, 4, "Y")); o.data.update()
    for a in (0, 1.0472, 2.0944, 3.1416, 4.1888, 5.236):
        x, z = .5 * math.cos(a + 1.5708), .5 * math.sin(a + 1.5708)
        poly("Hielo", "FFFFFF", None, [(-.06, 0), (.06, 0), (0, .2)], .08, (x, -.27, z), (1.5708, 0, a), .008)
    ell("Lueur", "7FE0FF", None, (0, -.3, 0), (.12, .06, .12))
def b_heal():
    cross = [(-.14, .55), (.14, .55), (.14, .14), (.55, .14), (.55, -.14), (.14, -.14), (.14, -.55), (-.14, -.55), (-.14, -.14), (-.55, -.14), (-.55, .14), (-.14, .14)]
    emb("Cruz", "F5EBD7", [(x * 1.18, z * 1.18) for x, z in cross], .1, -.2); emb("Cruz", "5CB256", cross, .12, -.27)
    for x, z in ((.6, .55), (-.62, -.5)): poly("Lueur", "BFFFA0", None, star_pts(4, .16, .05), .06, (x, -.3, z), front(), .01)
def b_burn():
    fl = [(0, .85), (.18, .55), (.38, .62), (.5, .2), (.46, -.25), (.25, -.6), (0, -.7), (-.25, -.6), (-.46, -.25), (-.4, .15), (-.2, .35), (-.14, .6)]
    poly("Lueur", "FF6A1A", None, fl, .12, (0, -.27, .05), front(), .03)
    poly("Lueur", "FFD23F", None, [(x * .55, z * .55 - .18) for x, z in fl], .12, (0, -.34, 0), front(), .02)
def b_poison():
    pts = [(0, .85), (.16, .5), (.34, .15), (.46, -.1), (.44, -.4), (.26, -.62), (0, -.7), (-.26, -.62), (-.44, -.4), (-.46, -.1), (-.34, .15), (-.16, .5)]
    poly("Gota", "9A4AD0", None, pts, .12, (0, -.27, -.02), front(), .03); poly("Gota", "C890F0", None, [(x * .3 - .12, z * .3 + .05) for x, z in pts], .06, (0, -.35, 0), front(), .01)
    for x, z, r in ((.62, .5, .12), (.72, .15, .08), (-.62, .45, .09)): ell("Burbuja", "9CFF6A", None, (x, -.3, z), (r, r * .5, r), seg=10, rings=6)
def b_ko():
    for s in (1, -1):
        poly("Cruz", "C8323C", None, [(-.1, -.7), (.1, -.7), (.1, .7), (-.1, .7)], .12, (0, -.27, 0), front(), .02)
        o = bpy.context.active_object; o.data.transform(__import__("mathutils").Matrix.Rotation(s * .785, 4, "Y")); o.data.update()
    for x, z in ((-.6, .55), (.6, .55)): poly("Lueur", "FFE680", None, star_pts(4, .14, .05), .05, (x, -.3, z), front(), .01)
STAT = [("etourdi", "3A3A6A", b_stun), ("garde", "2A4A7A", b_guard), ("concentration", "5A2A2A", b_focus), ("gel", "2A5A7A", b_freeze), ("soin", "2A5A3A", b_heal), ("brulure", "6A2A1A", b_burn), ("poison", "3A2A5A", b_poison), ("ko", "3A3A46", b_ko)]
TAILLES = [("minuscule", .35), ("mini", .6), ("normal", .85), ("grand", 1.15), ("geant", 1.6), ("colossal", 2.2)]
if not ONLY or "tailles" in ONLY:
    for n, s in TAILLES: print(n, taille(n, s))
if not ONLY or "mutations" in ONLY:
    for f in (mut_dore, mut_neon, mut_arc, mut_alien): print(f.__name__, f())
if not ONLY or "mutations" in ONLY or "celeste" in ONLY: print("mut_celeste", mut_celeste())
if not ONLY or "statuts" in ONLY:
    for n, c, f in STAT: print(n, stat(n, c, f))
