"""Bataille de boules de neige : viser, lancer, être touché."""
from author import Clip
from clips.common import feet, hands

CLIPS = []
S0 = dict(R=(0, 0, 0), P=(0, 0, 0), W=(0, 0, 0), N=(0, 0, 0))

c = Clip("snow_aim", 1.0, loop=True, usage="Viser : jambes fléchies, bras de lancer en arrière, bras libre pointé", props="none")
CLIPS.append(c)
A = dict(R=(-4, -10, 0), P=(0.0, -0.35, 0.15), W=(-6, 14, 0), N=(4, -8, 0), **feet(-0.25, 0.25, x=0.35, yl=-3.0, yr=-3.0))
c.k(0.0, **A, **hands((-0.95, 0.30, -1.15), (1.20, 0.55, 0.45)))
c.k(0.5, **{**A, "P": (0, -0.38, 0.15)}, **hands((-0.95, 0.34, -1.20), (1.22, 0.58, 0.47)))
c.k(1.0, **A, **hands((-0.95, 0.30, -1.15), (1.20, 0.55, 0.45)))
c.osc("P", 0.02, 2, comp=1)

# Lancer : armé -> relâché -> suivi (0,7 s) ; événement `release` au moment du lâcher
c = Clip("snow_throw", 0.7, usage="Lancer : armer, torsion, bras fouetté, suivi du geste", props="none")
CLIPS.append(c)
c.k(0.00, **{**A}, **hands((-0.95, 0.30, -1.15), (1.20, 0.55, 0.45)))
c.k(0.20, R=(-6, -20, 0), P=(0.05, -0.50, 0.25), W=(-8, 28, 0), N=(4, -14, 0), **feet(-0.30, 0.30, x=0.35), **hands((-0.95, 0.20, -1.00), (1.35, 0.95, 0.65)))
c.k(0.36, R=(-12, 22, 0), P=(-0.05, -0.30, -0.10), W=(-18, -32, 0), N=(8, 12, 0), **feet(-0.35, 0.30, x=0.35), **hands((-0.85, 0.05, -0.80), (0.55, 0.85, -1.45)))
c.k(0.70, R=(-8, 14, 0), P=(0, -0.40, -0.05), W=(-12, -16, 0), N=(6, 8, 0), **feet(-0.35, 0.30, x=0.35), **hands((-1.15, -0.30, -0.45), (0.35, -0.15, -1.15)))
c.event(0.36, "release")

c = Clip("snow_hit", 0.8, usage="Touché par une boule : sursaut, recul, secoue la tête", props="none")
CLIPS.append(c)
c.k(0.00, **S0, **feet(x=0.28), **hands((-1.30, -0.85, 0.05), (1.30, -0.85, 0.05)))
c.k(0.10, R=(14, 0, 3), P=(0, -0.10, 0.25), W=(14, 6, 4), N=(-12, 14, 0), **feet(x=0.28, zl=0.1, zr=0.2), **hands((-1.55, -0.20, 0.45), (1.55, -0.10, 0.50)))
c.k(0.30, R=(8, 0, -2), P=(0, -0.20, 0.15), W=(8, -6, -3), N=(-6, -18, 0), **feet(x=0.28, zl=0.1, zr=0.2), **hands((-1.45, -0.40, 0.30), (1.45, -0.40, 0.30)))
c.k(0.55, R=(2, 0, 0), P=(0, -0.05, 0.05), W=(2, 3, 0), N=(0, 8, 0), **feet(x=0.28), **hands((-1.35, -0.70, 0.12), (1.35, -0.70, 0.12)))
c.k(0.80, **S0, **feet(x=0.28), **hands((-1.30, -0.85, 0.05), (1.30, -0.85, 0.05)))
c.event(0.10, "impact")
