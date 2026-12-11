# FX d'eclosion : 6 eclats de coquille (un par rarete), poussiere, auras neon et doree. Neon = pieces `Lueur` / `Aureole`.
import sys
from cfx import *
ONLY = sys.argv[1:]
SHARDS = [("commun", "FFF4DC", "F0D8A8"), ("rare", "5FB8F0", "B8E4FF"), ("epique", "B070FF", "D8B0FF"), ("legendaire", "FFCD46", "FFE9A0"), ("mythique", "FF4A80", "FFA0C0"), ("secret", "40405A", "8A7AD0")]
def eclats(i, name, c, c2):
    import random; r = random.Random(11 + i * 7); new(); k = "coquille"
    nchips = 3 + i; npts = [3, 4, 3, 5, 4, 5][i]
    for j in range(nchips):
        L = (.38 - j * .02) * r.uniform(.8, 1.2); w = L * r.uniform(.45, .7)
        if npts == 3: pts = [(-w / 2, 0), (w / 2, 0), (r.uniform(-.1, .1), L)]
        elif npts == 4: pts = [(-w / 2, 0), (w / 2, .05), (w * .3, L), (-w * .4, L * .7)]
        else: pts = [(-w / 2, 0), (w / 2, 0), (w * .55, L * .5), (w * .1, L), (-w * .5, L * .55)]
        t = j / nchips * 6.283 + r.uniform(-.3, .3); d = .08 + (.22 if j else 0) + r.uniform(0, .1)
        poly("Eclat", c if j % 2 == 0 else c2, k, pts, .045, (math.cos(t) * d, math.sin(t) * d, .05 + L * .12), (r.uniform(-.9, -.4), r.uniform(-.3, .3), t + r.uniform(-1, 1)), bevel=.01)
    for j in range(2 + i):
        t = r.uniform(0, 6.283); d = r.uniform(.15, .55); s = .03 + .01 * (j % 2)
        ell("Lueur", {"secret": "C070FF", "legendaire": "FFE680"}.get(name, lighten(c, .7)), None, (math.cos(t) * d, math.sin(t) * d, .25 + r.random() * .3), (s, s, s), seg=8, rings=5)
    join("Eclat")
    return fin("fx_eclat_%d_%s" % (i + 1, name), .55, "fx")
def poussiere():
    new(); import random; r = random.Random(3)
    for i in range(18):
        t = r.uniform(0, 6.283); d = r.uniform(.15, .7); z = r.uniform(.05, .6)
        ell("Poussiere", ["F5EBD7", "E8D8B8", "FFF4D0"][i % 3], None, (math.cos(t) * d, math.sin(t) * d, z), (.045 + r.random() * .035,) * 3, seg=8, rings=5)
    for i in range(6):
        t = i / 6 * 6.283 + .3; ell("Lueur", "FFE9A8", None, (math.cos(t) * .45, math.sin(t) * .45, .2 + (i % 3) * .15), (.035, .035, .035), seg=8, rings=5)
    join("Poussiere")
    return fin("fx_poussiere_eclosion", .7, "fx")
def etoile4(name, c, loc, s):
    ell(name, c, None, loc, (s, s * .2, s * .2), seg=8, rings=5); ell(name, c, None, loc, (s * .2, s * .2, s), seg=8, rings=5)
def aura_neon():
    new()
    for i, (z, R, c) in enumerate([(.08, 1.0, "40F0FF"), (.55, .85, "FF40E0"), (1.0, .7, "8A6AFF")]):
        ring("Aureole", c, (0, 0, z), R, .055)
    for i in range(14):
        t = i / 14 * 6.283 * 1.5; z = .1 + i / 14 * .95; R = .95 - i / 14 * .25
        ell("Lueur", ["40F0FF", "FF40E0", "FFFFFF"][i % 3], None, (math.cos(t) * R, math.sin(t) * R, z), (.06, .06, .06), seg=8, rings=5)
    return fin("fx_aura_neon", 1.2, "fx")
def aura_doree():
    new()
    ring("Aureole", "FFCD46", (0, 0, .08), 1.0, .06); ring("Aureole", "FFE680", (0, 0, .7), .8, .05)
    for i in range(6):
        t = i / 6 * 6.283; etoile4("Lueur", "FFE680", (math.cos(t) * .92, math.sin(t) * .92, .3 + (i % 2) * .5), .13)
    for i in range(10):
        t = i / 10 * 6.283 + .3; ell("Lueur", "FFCD46", None, (math.cos(t) * .7, math.sin(t) * .7, .15 + (i % 5) * .2), (.04, .04, .04), seg=8, rings=5)
    return fin("fx_aura_doree", 1.2, "fx")
for i, (n, c, c2) in enumerate(SHARDS):
    if not ONLY or "eclats" in ONLY: print(n, eclats(i, n, c, c2))
if not ONLY or "poussiere" in ONLY: print("dust", poussiere())
if not ONLY or "aura" in ONLY: print("aura", aura_neon(), aura_doree())
