# Gardiens guards.dog (Gus), guards.wolf (Mara), guards.bear (Zed) + npc.raven. Pieces nommees selon BLENDER_REQUESTS.
import sys
from cfx import *
ONLY = sys.argv[1:]
def quad_legs(prefix_names, xs, ys, top, w, h, k, ftc, flen, fw, hh=None):
    for (nm, x, y) in prefix_names:
        seg((x, y, top), (x, y - .05, .35), w, w * .8, h, k, nm); ell(nm, h, k, (x, y - .12, .22), (w * .5, flen, .22)); 
        ell(nm, h, k, (x, y - .1, .3), (w * .5, w * .5, .35))

def dog():
    new(); c = "A0784A"; bl = "C89A64"; k = "fourrure"
    ell("Corps", c, k, (0, .35, 1.7), (.95, 1.55, .9), rot=(-.04, 0, 0)); ell("Ventre", bl, k, (0, .1, 1.35), (.7, 1.1, .55))
    seg((0, -.75, 1.75), (0, -1.35, 2.15), 1.35, 1.1, c, k, "Corps")
    ell("Tete", c, k, (0, -1.55, 2.2), (.78, .8, .7), rot=(.1, 0, 0)); ell("Museau", bl, k, (0, -2.2, 1.98), (.42, .55, .33), rot=(.12, 0, 0)); ell("Nez", "1E1E1E", None, (0, -2.72, 2.04), (.2, .13, .14))
    ell("Mancha", "6E4C2E", k, (.3, -1.5, 2.55), (.3, .3, .25))
    for sx in (-1, 1):
        ell("Oreille_G" if sx < 0 else "Oreille_D", "6E4C2E", k, (sx * .88, -1.5, 2.05), (.2, .42, .62), rot=(0, sx * -.2, 0))
        ell("Yeux", "2A1A10", None, (sx * .34, -2.15, 2.4), (.1, .07, .12)); ell("Ceja", "6E4C2E", k, (sx * .34, -2.1, 2.58), (.17, .06, .05), rot=(0, sx * -.4, 0))
        for nm, y in (("Av", -.85), ("Ar", 1.35)):
            n = "Patte_%s%s" % (nm, "G" if sx < 0 else "D")
            seg((sx * .62, y, 1.4), (sx * .62, y - .03, .3), .62, .52, c, k, n); ell(n, c, k, (sx * .62, y - .14, .17), (.34, .5, .2))
    ell("Collier", "E0574F", None, (0, -1.05, 1.95), (.7, .5, .78)); ell("Placa", "FFCD46", "metal", (0, -1.5, 1.75), (.17, .06, .17))
    for i in range(3): ell("Queue", c if i < 2 else bl, k, (0, 1.95 + i * .2, 2.0 + i * .17), (.3, .34, .3), rot=(.6, 0, 0))
    join_all("Corps", "Queue", "Patte_AvG", "Patte_AvD", "Patte_ArG", "Patte_ArD")
    return fin("guards_dog_gus", 2.6, "guards")  # longueur <= 5

def wolf():
    new(); c = "8C8C99"; bl = "D6D6DE"; k = "fourrure"; dk = "5E5E6C"
    ell("Corps", c, k, (0, .8, 2.5), (.98, 2.0, .95), rot=(-.08, 0, 0)); ell("Ventre", bl, k, (0, .5, 2.05), (.75, 1.5, .55))
    seg((0, -.9, 2.6), (0, -1.9, 3.1), 1.15, .85, c, k, "Corps")
    for i, y in enumerate((-1.3, -1.0)): ell("Corps", dk, k, (0, y + .3, 3.05 - i * .15), (.8, .5, .6))
    ell("Tete", c, k, (0, -2.15, 3.05), (.72, .85, .62), rot=(.15, 0, 0)); ell("Museau", bl, k, (0, -3.0, 2.82), (.3, .85, .26), rot=(.12, 0, 0)); ell("Nez", "1E1E24", None, (0, -3.82, 2.82), (.17, .13, .12))
    ell("Ventre", bl, k, (0, -3.0, 2.6), (.24, .75, .1), rot=(.12, 0, 0))
    for sx in (-1, 1):
        spike("Oreille_G" if sx < 0 else "Oreille_D", c, k, (sx * .35, -1.95, 3.45), (sx * .55, -1.85, 4.35), .27)
        ell("Yeux", "FFD23F", None, (sx * .33, -2.62, 3.18), (.14, .09, .07), rot=(0, sx * .35, 0)); ell("Ceja", dk, k, (sx * .33, -2.55, 3.32), (.2, .07, .05), rot=(0, sx * .5, 0))
        for nm, y in (("Av", -.8), ("Ar", 2.0)):
            n = "Patte_%s%s" % (nm, "G" if sx < 0 else "D")
            seg((sx * .6, y, 2.3), (sx * .6, y - .05, .3), .8, .55, dk if nm == "Av" else c, k, n); ell(n, dk if nm == "Av" else c, k, (sx * .6, y - .16, .17), (.34, .55, .2))
    ring("Collier", "4A4A52", (0, -1.55, 2.95), .72, .11, rot=(.35, 0, 0))
    for i in range(6):
        t = i / 6 * 6.283; spike("Collier", "C8CCD6", "metal", (math.cos(t) * .74, -1.55 + math.sin(t) * .74 * .94, 2.95 + math.sin(t) * .26), (math.cos(t) * .98, -1.55 + math.sin(t) * .98 * .94, 2.95 + math.sin(t) * .35), .09, v=5)
    for i, (y, z, r) in enumerate([(2.7, 2.6, .5), (3.25, 2.35, .56), (3.85, 1.95, .5), (4.3, 1.5, .34)]): ell("Queue", c if i % 2 == 0 else bl, k, (0, y, z), (.6, .8, .6), rot=(.6, 0, 0))
    join_all("Corps", "Queue", "Collier", "Patte_AvG", "Patte_AvD", "Patte_ArG", "Patte_ArD")
    return fin("guards_wolf_mara", 3.35, "guards")  # longueur <= 7

def bear():
    new(); c = "5A3C28"; bl = "8A6A48"; ar = "6E7280"; k = "fourrure"; ar2 = "8E93A0"
    for sx in (-1, 1):
        n = "Jambe_G" if sx < 0 else "Jambe_D"
        seg((sx * .95, 0, 2.2), (sx * 1.0, -.05, .4), 1.5, 1.2, c, k, n); ell(n, darken(c, .8), k, (sx * 1.0, -.45, .3), (.75, 1.0, .35))
        for j in (-1, 0, 1): spike(n, "E8E0C8", None, (sx * 1.0 + j * .3, -1.3, .28), (sx * 1.0 + j * .3, -1.65, .15), .09, v=5)
        n = "Bras_G" if sx < 0 else "Bras_D"
        seg((sx * 2.0, 0, 4.4), (sx * 2.7, -.5, 2.2), 1.5, 1.3, c, k, n); ell(n, darken(c, .85), k, (sx * 2.8, -.6, 1.85), (.75, .7, .7))
        for j in (-1, 0, 1): spike(n, "E8E0C8", None, (sx * 2.8 + j * .3, -1.05, 1.7), (sx * 2.8 + j * .32, -1.45, 1.45), .1, v=5)
    ell("Corps", c, k, (0, 0, 3.5), (1.75, 1.4, 1.75)); ell("Ventre", bl, k, (0, -.5, 3.1), (1.1, .9, 1.2))
    ell("Tete", c, k, (0, -.35, 5.2), (1.05, .95, .9)); ell("Tete", bl, k, (0, -1.1, 4.95), (.55, .55, .4)); ell("Nez", "1E1E1E", None, (0, -1.6, 5.05), (.25, .18, .17))
    for sx in (-1, 1):
        ell("Tete", c, k, (sx * .8, -.1, 5.95), (.35, .25, .35))
        ell("Yeux", "FF5050", None, (sx * .42, -1.2, 5.42), (.13, .08, .09), rot=(0, sx * .3, 0)); ell("Ceja", "2E1E14", k, (sx * .42, -1.15, 5.7), (.3, .1, .09), rot=(0, sx * .5, 0))
    join_all("Tete")
    # armure : epaulieres, plastron, ceinture, casque en pieces fusionnees
    for sx in (-1, 1):
        ell("Armure", ar, "metal", (sx * 2.15, 0, 4.55), (.95, .9, .6)); ell("Armure", ar2, "metal", (sx * 2.25, 0, 4.75), (.55, .55, .35))
        spike("Armure", ar2, "metal", (sx * 2.2, 0, 5.0), (sx * 2.3, 0, 5.5), .2, v=6)
        ell("Armure", ar, "metal", (sx * 2.7, -.5, 2.7), (.5, .5, .55))
    ell("Armure", ar, "metal", (0, -.95, 3.8), (1.35, .55, 1.05)); ell("Armure", ar2, "metal", (0, -1.4, 3.8), (.6, .18, .6))
    ring("Armure", "3A3A42", (0, 0, 2.45), 1.6, .22)
    join("Armure")
    return fin("guards_bear_zed", 5.3, "guards")  # largeur <= 6

def raven():
    new(); d = "1C1C24"; m = "2E2E3C"; bk = "3A3A44"; k = "fourrure"
    ell("Corps", d, k, (0, 0, .5), (.24, .38, .24), rot=(-.3, 0, 0)); ell("Pecho", m, k, (0, -.12, .5), (.17, .22, .17), rot=(-.3, 0, 0))
    ell("Cuello", d, k, (0, -.25, .66), (.13, .13, .15)); ell("Tete", d, k, (0, -.33, .78), (.145, .16, .13))
    spike("Bec", bk, None, (0, -.44, .78), (0, -.9, .72), .075); spike("Bec", "1E1E24", None, (0, -.44, .755), (0, -.8, .62), .055)
    join("Bec")
    for sx in (-1, 1):
        ell("Yeux", "E8B020", None, (sx * .09, -.44, .82), (.035, .022, .035)); ell("Ceja", "0E0E14", None, (sx * .09, -.45, .865), (.06, .02, .02), rot=(0, sx * -.5, 0))
        nm = "Aile_G" if sx < 0 else "Aile_D"
        fan(nm, [m, d, m, d], sx, (sx * .2, .05, .62), [1.1, .85, .62, .4, .22, .08], [.65, .8, .9, .95, .85, .7], k, wid=.085, thick=.028, fwd=.06) if False else None
        for i, (a, L) in enumerate(zip([1.1, .85, .62, .4, .22], [.6, .78, .88, .9, .8])):
            dd = V(sx * math.cos(a), .06 * i, math.sin(a)).normalized(); cc = V(sx * .2, .05, .62) + dd * (L / 2)
            ell(nm, [m, d][i % 2], k, tuple(cc), (L / 2, .085, .028), rot=(0, -sx * a, 0))
        ell(nm, d, k, (sx * .28, .05, .62), (.17, .22, .07), rot=(0, sx * .3, 0))
        seg((sx * .1, .05, .34), (sx * .11, -.02, .06), .06, .045, bk, None, "Pata"); ell("Pata", "1E1E24", None, (sx * .11, -.1, .03), (.06, .13, .03))
    join_all("Aile_G", "Aile_D", "Pata")
    for i in range(3): ell("Cola", d if i != 1 else m, k, ((i - 1) * .1, .55, .38 - abs(i - 1) * .02), (.075, .3, .03), rot=(.25, 0, (i - 1) * .28))
    join("Cola")
    return fin("npc_raven", 1.2, "guards")

def fan(name, cols, sx, root, angs, lens, k, wid=.08, thick=.03, yb=.0, fwd=.0):
    for i, (a, L) in enumerate(zip(angs, lens)):
        d = V(sx * math.cos(a), yb + fwd * i, math.sin(a)).normalized(); c = Vector(root) + d * (L / 2)
        ell(name, cols[i % len(cols)], k, tuple(c), (L / 2, wid, thick), rot=(0, -sx * a, 0))

ALL = {"dog": dog, "wolf": wolf, "bear": bear, "raven": raven}
for k_, f in ALL.items():
    if not ONLY or k_ in ONLY: print(k_, f())
