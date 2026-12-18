"""Course : départ, arrivée, podium."""
from author import Clip
from clips.common import feet, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

# Départ : accroupi sur la ligne, bâtons plantés devant (boucle, tension)
c = add(Clip("race_ready", 1.6, loop=True, usage="Sur la ligne de départ : accroupi, bâtons plantés, respiration tendue"))
Rd = dict(R=(-18, 0, 0), P=(0, -0.80, 0.35), W=(-34, 0, 0), N=(30, 0, 0), **feet(0.15, -0.15), **hands((-1.0, -0.05, -1.35), (1.0, -0.05, -1.35)))
c.k(0.0, **Rd); c.k(0.8, **{**Rd, "P": (0, -0.84, 0.35), "W": (-37, 0, 0)}); c.k(1.6, **Rd)
c.osc("R", 0.5, 2, comp=2)

# Départ lancé : poussée explosive (0,7 s)
c = add(Clip("race_go", 0.7, usage="Top départ : extension, bras qui tirent vers l'arrière, passage en poussée"))
c.k(0.00, **Rd)
c.k(0.15, R=(-14, 0, 0), P=(0, -0.55, 0.30), W=(-20, 0, 0), N=(20, 0, 0), **feet(0.10, -0.10), **hands((-1.05, 0.30, -1.40), (1.05, 0.30, -1.40)))
c.k(0.40, R=(-12, 0, 0), P=(0, -0.65, 0.20), W=(-30, 0, 0), N=(18, 0, 0), **feet(0.10, -0.10), **hands((-1.15, -0.70, 0.45), (1.15, -0.70, 0.45)))
c.k(0.70, R=(-6, 0, 0), P=(0, -0.45, 0.22), W=(-18, 0, 0), N=(16, 0, 0), **feet(0.10, -0.10), **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))
c.event(0.15, "launch")

# Arrivée : bras levés, poing serré (boucle)
c = add(Clip("finish_celebrate", 2.0, loop=True, usage="Franchissement de la ligne : bras levés, poing serré, tête haute"))
F = dict(R=(4, 0, 0), P=(0, -0.20, 0.0), W=(8, 0, 0), N=(-10, 0, 0), **feet(0.05, -0.05))
c.k(0.0, **F, **hands((-1.15, 1.35, -0.25), (1.35, 1.75, -0.05)))
c.k(1.0, **{**F, "P": (0, -0.12, 0.0), "N": (-14, 8, 0)}, **hands((-1.30, 1.45, -0.15), (1.25, 1.55, -0.20)))
c.k(2.0, **F, **hands((-1.15, 1.35, -0.25), (1.35, 1.75, -0.05)))
c.osc("P", 0.03, 2, comp=1)

# Podium : 1 (bras levés), 2 (salut de la main), 3 (poing sur la poitrine)
def podium(name, usage, hl, hr, tilt):
    c = add(Clip(name, 2.4, loop=True, usage=usage, props="none"))
    S = dict(R=(0, 0, 0), P=(0, 0, 0), W=(0, 0, 0), N=(-4, 0, 0), **feet(x=0.28))
    c.k(0.0, **S, **hands(*hl)); c.k(1.2, **{**S, "R": (0, 0, tilt), "P": (0, 0.02, 0)}, **hands(*hr)); c.k(2.4, **S, **hands(*hl))
    c.osc("P", 0.02, 2, comp=1)
podium("podium_1", "Podium, 1re place : bras en V, grand sourire", ((-1.25, 1.65, -0.10), (1.25, 1.65, -0.10)), ((-1.20, 1.55, -0.15), (1.20, 1.75, -0.05)), 2)
podium("podium_2", "Podium, 2e place : un bras levé, l'autre salue", ((-1.30, -0.85, 0.05), (1.20, 1.45, -0.20)), ((-1.30, -0.85, 0.05), (1.25, 1.65, -0.10)), -2)
podium("podium_3", "Podium, 3e place : poing sur la poitrine, fierté", ((-1.30, -0.85, 0.05), (0.55, 0.30, -0.75)), ((-1.30, -0.85, 0.05), (0.50, 0.40, -0.75)), 1)
