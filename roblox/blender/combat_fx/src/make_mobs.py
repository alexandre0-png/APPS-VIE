# Mobs de combat (style unique : formes arrondies, pieces separees, couleurs plates + texture). Usage: python3 make_mobs.py [cle...]
import sys
from cfx import *
ONLY = sys.argv[1:]
def eyes(n, col, pts, r):
    for p in pts: ell("Yeux", col, None, p, r)


def fan(name, cols, sx, root, angs, lens, k, wid=.08, thick=.03, yb=.0, fwd=.0):
    """Aile en eventail : plumes allongees le long d'une direction, partant de `root`."""
    for i, (a, L) in enumerate(zip(angs, lens)):
        d = V(sx * math.cos(a), yb + fwd * i, math.sin(a)).normalized(); c = Vector(root) + d * (L / 2)
        ell(name, cols[i % len(cols)], k, tuple(c), (L / 2, wid, thick), rot=(0, -sx * a, 0))

def golem():
    new(); k = "rocher"; st = "767C88"; dk = "5A606C"; mo = "5CA052"; mo2 = "4B8E45"
    for sx in (-1, 1):
        ell("Jambe", dk, k, (sx * .19, 0, .17), (.15, .15, .17)); ell("Pie", st, k, (sx * .19, -.05, .05), (.17, .22, .06))
        seg((sx * .38, 0, .66), (sx * .5, -.1, .3), .26, .3, st, k, "Bras"); ell("Puno", dk, k, (sx * .51, -.13, .2), (.17, .17, .16))
        ell("Hombro", dk, k, (sx * .38, 0, .68), (.2, .2, .16)); spike("Pua", "9AA0AC", k, (sx * .4, 0, .8), (sx * .5, .02, 1.0), .07)
    ell("Corps", st, k, (0, 0, .5), (.34, .27, .3)); ell("Ventre", dk, k, (0, -.12, .42), (.22, .17, .2))
    ell("Tete", st, k, (0, -.1, .86), (.19, .17, .15)); ell("Ceja", dk, k, (0, -.22, .93), (.2, .06, .04))
    eyes("Yeux", "FFB020", [(sx * .08, -.25, .88) for sx in (-1, 1)], (.04, .025, .03))
    ell("Boca", "2A2A32", None, (0, -.26, .8), (.07, .02, .025))
    ell("Mousse", mo, "feuille", (0, .05, .78), (.3, .24, .1)); ell("Mousse", mo2, "feuille", (-.17, 0, .84), (.12, .1, .07)); ell("Mousse", mo, "feuille", (.2, .05, .8), (.13, .11, .07))
    ell("Mousse", mo2, "feuille", (-.38, 0, .78), (.15, .13, .06)); ell("Mousse", mo, "feuille", (.2, -.1, .98), (.08, .07, .05)); ell("Mousse", mo2, "feuille", (0, .12, .46), (.22, .1, .2))
    ell("Lueur", "9CFF6A", None, (0, -.255, .52), (.025, .01, .09), rot=(0, 0, .35)); ell("Lueur", "9CFF6A", None, (.05, -.255, .46), (.02, .01, .06), rot=(0, 0, -.5))
    return fin("mob_golem_mousse", 1.0, "mobs")

def lutin():
    new(); r = "C8381E"; o = "F08A30"; dk = "3A1A1A"
    ell("Corps", r, "fourrure", (0, 0, .46), (.17, .13, .2)); ell("Ventre", o, "fourrure", (0, -.07, .43), (.11, .08, .15))
    ell("Tete", "E04A28", "fourrure", (0, -.03, .8), (.21, .18, .17))
    for sx in (-1, 1):
        spike("Oreille", r, "fourrure", (sx * .18, 0, .84), (sx * .46, .02, .98), .07); spike("Corne", dk, None, (sx * .1, -.04, .93), (sx * .15, -.06, 1.12), .045)
        ell("Yeux", "FFE040", None, (sx * .085, -.19, .83), (.05, .018, .03), rot=(0, sx * .4, 0)); ell("Ceja", dk, None, (sx * .09, -.2, .88), (.06, .015, .015), rot=(0, sx * -.5, 0))
        seg((sx * .15, 0, .56), (sx * .3, -.12, .42), .08, .06, r, "fourrure", "Brazo"); ell("Garra", dk, None, (sx * .32, -.16, .4), (.06, .07, .05))
        seg((sx * .08, 0, .28), (sx * .1, -.03, .06), .1, .08, r, "fourrure", "Pierna"); ell("Pie", dk, None, (sx * .1, -.07, .03), (.07, .11, .035))
    ell("Boca", dk, None, (0, -.2, .73), (.09, .02, .035))
    for sx in (-1, 1): spike("Diente", "F5EBD7", None, (sx * .04, -.215, .745), (sx * .04, -.22, .7), .015)
    for i, (x, h) in enumerate([(-.1, .3), (0, .4), (.1, .28)]): spike("Lueur", "FF9640" if i != 1 else "FFD23F", None, (x, 0, .93), (x * 1.3, .02, .93 + h), .07)
    seg((0, .1, .36), (0, .24, .3), .07, .06, r, "fourrure", "Cola"); seg((0, .24, .3), (0, .33, .45), .06, .04, r, "fourrure", "Cola")
    spike("Lueur", "FF9640", None, (0, .33, .45), (0, .38, .68), .08)
    ell("Lueur", "FFD23F", None, (.32, -.02, .6), (.03, .03, .03)); ell("Lueur", "FF9640", None, (-.34, .04, .75), (.025, .025, .025))
    return fin("mob_lutin_braises", .9, "mobs")

def meduse():
    # v2 : plus volumineuse (cloche large, tentacules epais, hauteur 1,35)
    new(); b = "8FB8E8"; l = "D8F0FF"; dp = "5A78C0"
    ell("Cloche", b, None, (0, 0, .85), (.62, .62, .42)); ell("Cloche", l, None, (0, -.05, .93), (.46, .46, .29)); ell("Anneau", dp, None, (0, 0, .6), (.64, .64, .08))
    ell("Lueur", "7FE0FF", None, (0, 0, .82), (.26, .26, .17))
    for sx in (-1, 1): ell("Yeux", "B070FF", None, (sx * .2, -.585, .78), (.09, .05, .115)); ell("Ceja", dp, None, (sx * .2, -.57, .93), (.13, .03, .035), rot=(0, sx * -.5, 0))
    import random; rnd = random.Random(7)
    for i in range(8):
        t = i / 8 * 6.283; x, y = math.cos(t) * .45, math.sin(t) * .45
        seg((x, y, .6), (x * 1.15, y * 1.15, .3), .14, .11, dp if i % 2 else b, None, "Tentacule")
        seg((x * 1.15, y * 1.15, .3), (x * 1.25 + rnd.uniform(-.05, .05), y * 1.25, .04), .11, .06, dp if i % 2 else b, None, "Tentacule")
    for i, sx in enumerate((-1, 0, 1)):
        seg((sx * .17, -.12 + (i % 2) * .2, .6), (sx * .24, -.2, .33), .2, .15, l, None, "Brazo"); seg((sx * .24, -.2, .33), (sx * .2, -.3, .06), .15, .09, l, None, "Brazo")
        ell("Lueur", "B070FF", None, (sx * .2, -.3, .05), (.07, .07, .07))
    for i in range(3): ell("Niebla", "E8F2FF", None, ((i - 1) * .4, .15 * (i % 2) - .3, .07), (.25, .22, .08))
    join_all("Tentacule", "Brazo")
    return fin("mob_meduse_brumeuse", 1.35, "mobs")

def chevalier():
    new(); w = "7A4E2C"; w2 = "96622C"; st = "8A8FA0"; vi = "3A2A5A"; gd = "E8B923"
    for sx in (-1, 1): ell("Pie", "4A3220", "bois", (sx * .17, 0, .06), (.12, .15, .07)); ell("Pata", w2, "bois", (sx * .17, 0, .17), (.07, .07, .1))
    B("Armario", w, (0, 0, .58), (.54, .32, .6), "bois")
    for sx in (-1, 1):
        B("Puerta", w2, (sx * .13, -.165, .58), (.24, .03, .5), "bois"); ell("Poignee", gd, "metal", (sx * .035, -.2, .58), (.025, .025, .06))
    ell("Cornisa", "5A3A20", "bois", (0, 0, .91), (.31, .19, .04))
    seg((.3, 0, .8), (.42, -.12, .62), .13, .11, vi, "tissu", "Manga"); ell("Mano", "2A2A32", None, (.43, -.14, .58), (.06, .06, .06))
    seg((-.3, 0, .8), (-.4, -.1, .6), .13, .11, vi, "tissu", "Manga"); ell("Mano", "2A2A32", None, (-.41, -.12, .57), (.06, .06, .06))
    ell("Hombro", st, "metal", (.3, 0, .86), (.13, .12, .08)); ell("Hombro", st, "metal", (-.3, 0, .86), (.13, .12, .08))
    B("Escudo", w2, (-.5, -.16, .6), (.05, .26, .38), "bois"); ell("Luna", "FFCD46", None, (-.535, -.16, .62), (.015, .08, .1)); B("Escudo", "6E4C2E", (-.5, -.16, .6), (.04, .3, .06), "bois")
    seg((.45, -.14, .5), (.45, -.45, .95), .04, .035, "D0D4DE", "metal", "Espada"); B("Guarda", gd, (.45, -.2, .56), (.2, .04, .04), "metal")
    ell("Casco", st, "metal", (0, -.01, 1.05), (.16, .16, .15)); ell("Visera", "1A1A22", None, (0, -.15, 1.05), (.12, .025, .04))
    eyes("Yeux", "C070FF", [(sx * .055, -.172, 1.05) for sx in (-1, 1)], (.035, .012, .02))
    spike("Plume", "8A3AC8", None, (0, .02, 1.17), (0, .16, 1.38), .05); ell("Cresta", "6E4C9A", None, (0, 0, 1.17), (.025, .17, .05))
    spike("Lueur", "9A5AFF", None, (-.2, .2, .7), (-.3, .3, 1.0), .06); spike("Lueur", "9A5AFF", None, (.22, .2, .75), (.34, .28, 1.05), .05)
    return fin("mob_chevalier_armoire", 1.0, "mobs")

def corneille():
    new(); d = "2A3048"; m = "4A5878"; lt = "6A7AA0"; bk = "3A3A44"
    ell("Corps", d, "fourrure", (0, 0, .42), (.2, .3, .2), rot=(-.35, 0, 0)); ell("Pecho", m, "fourrure", (0, -.1, .4), (.14, .17, .14), rot=(-.35, 0, 0))
    ell("Cuello", d, "fourrure", (0, -.2, .56), (.11, .11, .13)); ell("Tete", d, "fourrure", (0, -.27, .65), (.125, .13, .115))
    spike("Pico", bk, None, (0, -.37, .64), (0, -.7, .6), .06); spike("Pico", "1E1E24", None, (0, -.37, .625), (0, -.62, .53), .045)
    eyes("Yeux", "FFE040", [(sx * .07, -.355, .685) for sx in (-1, 1)], (.028, .02, .03))
    for sx in (-1, 1):
        ell("Ceja", "1A1A24", None, (sx * .07, -.355, .725), (.05, .015, .015), rot=(0, sx * -.5, 0))
        fan("Aile_G" if sx < 0 else "Aile_D", [lt, m, d], sx, (sx * .16, .05, .55), [1.25, 1.0, .8, .6, .4, .2], [.55, .68, .8, .85, .8, .7], "fourrure", wid=.075, thick=.025, fwd=.05)
        ell("Aile_G" if sx < 0 else "Aile_D", m, "fourrure", (sx * .24, .04, .55), (.13, .2, .06), rot=(0, sx * .3, 0))
        spike("Lueur", "FFE040", None, (sx * .55, .12, 1.0), (sx * .6, .14, 1.22), .035)
        seg((sx * .08, .04, .28), (sx * .09, -.03, .06), .045, .035, "3A3A44", None, "Pata"); ell("Garra", "1E1E24", None, (sx * .09, -.08, .025), (.06, .1, .025))
    for i in range(3): ell("Cola", d if i != 1 else m, "fourrure", ((i - 1) * .08, .42, .34 - abs(i - 1) * .02), (.06, .2, .025), rot=(.2, 0, (i - 1) * .28))
    spike("Lueur", "FFE040", None, (0, -.26, .75), (0, -.24, .98), .045); spike("Lueur", "FFE040", None, (.05, -.24, .75), (.14, -.2, .93), .035); spike("Lueur", "FFFFFF", None, (-.05, -.24, .75), (-.12, -.2, .9), .03)
    join_all("Aile_G", "Aile_D")
    return fin("mob_corneille_tempete", 1.0, "mobs")

def champignon():
    new(); cr = "C8323C"; sp = "F5EBD7"; stm = "E8D8B8"
    for sx in (-1, 1): ell("Pie", "8A6A3A", "bois", (sx * .13, -.03, .05), (.12, .16, .06))
    ell("Tronco", stm, "tissu", (0, 0, .34), (.19, .19, .27)); ell("Pliegues", "D8B890", None, (0, 0, .66), (.33, .33, .04))
    ell("Sombrero", cr, "tissu", (0, 0, .78), (.4, .4, .2))
    for i, (x, y, z, r) in enumerate([(0, 0, .97, .09), (.18, -.1, .9, .075), (-.2, -.05, .9, .08), (.1, .2, .9, .07), (-.12, .2, .9, .065), (.04, -.27, .84, .07)]):
        ell("Mancha", sp, None, (x, y, z), (r, r, r * .35))
    ell("Ceja", "5A1A22", None, (0, -.17, .56), (.17, .03, .035))
    eyes("Yeux", "FFE040", [(sx * .07, -.185, .45) for sx in (-1, 1)], (.04, .02, .05))
    for sx in (-1, 1): ell("Ceja", "5A1A22", None, (sx * .07, -.18, .575), (.07, .02, .02), rot=(0, sx * -.6, 0))
    ell("Boca", "5A2A2A", None, (0, -.19, .33), (.07, .02, .045))
    for sx in (-1, 1):
        seg((sx * .18, 0, .4), (sx * .36, -.1, .28), .09, .08, stm, "tissu", "Brazo"); ell("Mano", stm, None, (sx * .38, -.12, .27), (.06, .06, .06))
    seg((.38, -.12, .3), (.38, -.12, .46), .02, .02, "6E4C2E", None, "Mango")
    ell("Campana", "E8B923", "metal", (.38, -.12, .6), (.13, .13, .13)); ell("Campana", "C49A1A", "metal", (.38, -.12, .48), (.15, .15, .035)); ell("Badajo", "6E4C2E", None, (.38, -.12, .44), (.035, .035, .035))
    for i in range(7):
        t = i / 7 * 6.283; ell("Lueur", "9CFF6A", None, (math.cos(t) * .52, math.sin(t) * .52, .55 + .1 * (i % 2)), (.03, .03, .03))
    return fin("mob_champignon_sonneur", 1.0, "mobs")

def ver():
    new(); c = "5A6A9A"; c2 = "7A8AC0"; cr = "8FE8FF"
    pts = [V(0, .52, .13), V(0, .47, .3), V(0, .36, .5), V(0, .2, .66), V(0, .0, .76), V(0, -.18, .78)]
    rs = [.18, .2, .22, .23, .24, .24]
    for i, (p, r) in enumerate(zip(pts, rs)):
        ell("Seg", c if i % 2 == 0 else c2, "ecailles", tuple(p), (r, r, r * .95))
        if i >= 1: spike("Lueur", cr, None, tuple(p + V(0, .03, r * .7)), tuple(p + V(0, .1, r * 1.9)), r * .4, v=5)
    spike("Lueur", cr, None, (0, .52, .2), (0, .6, .5), .09)
    hc = V(0, -.33, .76)
    ell("Tete", c2, "ecailles", tuple(hc), (.25, .24, .22)); ell("Boca", "2A1A2A", None, (0, hc.y - .17, hc.z - .02), (.17, .1, .17))
    for i in range(8):
        t = i / 8 * 6.283; ell("Diente", "F5EBD7", None, (math.cos(t) * .15, hc.y - .22, hc.z - .02 + math.sin(t) * .15), (.03, .03, .03))
    eyes("Yeux", "FF6AA0", [(sx * .13, hc.y - .1, hc.z + .13) for sx in (-1, 1)], (.04, .03, .045))
    for sx in (-1, 1): spike("Cuerno", cr, None, (sx * .12, hc.y + .02, hc.z + .2), (sx * .2, hc.y + .1, hc.z + .5), .06, v=5)
    for (x, y, h) in [(.2, .3, .35), (-.22, .1, .45), (.3, -.05, .3), (-.3, -.2, .3), (.15, -.35, .25), (-.12, .45, .25)]:
        spike("Lueur", cr, None, (x, y, .02), (x * 1.2, y, h), .08, v=5)
    ell("Base", "4A5070", "rocher", (0, .1, .04), (.5, .55, .05))
    return fin("mob_ver_cristal", 1.0, "mobs")

def gargouille():
    new(); st = "6E7480"; dk = "4E5460"; bone = "C8C0B0"; gd = "FFCD46"
    ell("Corps", st, "pierre", (0, 0, .46), (.3, .26, .3), rot=(.25, 0, 0)); ell("Ventre", dk, "pierre", (0, -.1, .4), (.2, .14, .2), rot=(.25, 0, 0))
    ell("Tete", st, "pierre", (0, -.24, .78), (.21, .19, .17)); ell("Hocico", dk, "pierre", (0, -.4, .73), (.12, .12, .08))
    ell("Ceja", dk, "pierre", (0, -.36, .85), (.22, .05, .04), rot=(.3, 0, 0))
    eyes("Yeux", "FF3030", [(sx * .09, -.42, .81) for sx in (-1, 1)], (.04, .02, .035))
    for sx in (-1, 1):
        spike("Diente", "F5EBD7", None, (sx * .06, -.5, .7), (sx * .06, -.52, .6), .025); spike("Corne", "3A3F4A", None, (sx * .12, -.2, .92), (sx * .3, -.12, 1.2), .06)
        seg((sx * .26, -.02, .6), (sx * .38, -.2, .3), .17, .2, st, "pierre", "Bras"); ell("Garra", dk, "pierre", (sx * .4, -.25, .12), (.14, .17, .1))
        for j in (-1, 0, 1): spike("Garra", bone, None, (sx * .4 + j * .06, -.35, .1), (sx * .4 + j * .06, -.48, .04), .025, v=5)
        ell("Muslo", st, "pierre", (sx * .24, .1, .22), (.17, .22, .2)); ell("Pie", dk, "pierre", (sx * .26, -.1, .06), (.14, .2, .07))
        fan("Aile_G" if sx < 0 else "Aile_D", [dk, st], sx, (sx * .2, .12, .78), [1.2, .95, .7, .45, .25], [.6, .8, .85, .8, .65], "pierre", wid=.1, thick=.03, fwd=.06)
        seg((sx * .2, .12, .78), (sx * .62, .2, 1.3), .07, .05, bone, None, "Ala")
    for i in range(4): seg((0, .22 + i * .14, .26 - i * .02), (0, .22 + (i + 1) * .14, .24 - (i + 1) * .02), .13 - i * .02, .11 - i * .02, st, "pierre", "Cola")
    spike("Cola", "3A3F4A", None, (0, .8, .2), (0, .98, .22), .09)
    # Accessoire de boss : couronne d'or a pointes
    ring("Accessoire", gd, (0, -.24, 1.0), .15, .03)
    for i in range(5):
        t = i / 5 * 6.283; x, y = math.cos(t) * .15, -.24 + math.sin(t) * .15
        spike("Accessoire", gd, None, (x, y, 1.0), (x * 1.2, -.24 + (y + .24) * 1.2, 1.2), .035, v=5)
    join("Accessoire")
    ring("Aureole", "C070FF", (0, -.24, 1.32), .22, .02)
    join_all("Aile_G", "Aile_D")
    return fin("mob_gargouille_boss", 1.3, "mobs")

ALL = {"golem": golem, "lutin": lutin, "meduse": meduse, "chevalier": chevalier, "corneille": corneille, "champignon": champignon, "ver": ver, "gargouille": gargouille}
for k, f in ALL.items():
    if not ONLY or k in ONLY: print(k, f())
