"""Saut (ski) : préparation, décollage, vol, réception ; vrille, salto, grind."""
from author import Clip
from clips.common import feet, feet_rot, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

# Préparation : accroupissement + bras en arrière (anticipation), 0,45 s
c = add(Clip("jump_prep", 0.45, usage="Charge d'ollie : accroupi, bras en arrière (anticipation du saut)"))
c.k(0.00, R=(-6, 0, 0), P=(0, -0.45, 0.22), W=(-18, 0, 0), N=(16, 0, 0), **feet(0.10, -0.10), **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))
c.k(0.45, R=(-14, 0, 0), P=(0, -1.00, 0.45), W=(-34, 0, 0), N=(24, 0, 0), stop=True, **feet(0.10, -0.10), **hands((-1.15, -0.85, 0.40), (1.15, -0.85, 0.40)))
c.event(0.45, "ready")

# Décollage : extension explosive, bras vers l'avant et le haut (0,35 s)
c = add(Clip("jump_takeoff", 0.35, usage="Impulsion : extension des jambes, bras qui montent, pieds qui quittent la neige"))
c.k(0.00, R=(-14, 0, 0), P=(0, -1.00, 0.45), W=(-34, 0, 0), N=(24, 0, 0), **feet(0.10, -0.10), **hands((-1.15, -0.85, 0.40), (1.15, -0.85, 0.40)))
c.k(0.06, R=(-8, 0, 0), P=(0, -0.50, 0.25), W=(-18, 0, 0), N=(14, 0, 0), **feet(0.10, -0.10), **hands((-1.55, 0.10, -0.20), (1.55, 0.10, -0.20)))   # bras par l'extérieur
c.k(0.12, R=(-2, 0, 0), P=(0, 0.02, 0.05), W=(-4, 0, 0), N=(8, 0, 0), **feet(0.10, -0.10), **hands((-1.15, 0.75, -1.05), (1.15, 0.75, -1.05)))
c.k(0.35, R=(2, 0, 0), P=(0, -0.20, 0.0), W=(2, 0, 0), N=(2, 0, 0), **feet(0.10, -0.10, yl=-2.65, yr=-2.65, pl=-10, pr=-10), **hands((-1.30, 0.55, -0.95), (1.30, 0.55, -0.95)))
c.event(0.12, "leave")

# Vol : suspendu, genoux pliés, bras d'équilibre (1,2 s, boucle)
c = add(Clip("jump_air", 1.2, loop=True, usage="En l'air : posture détendue, légers mouvements des bras (équilibre)"))
A = dict(R=(2, 0, 0), P=(0, -0.25, 0.05), W=(-6, 0, 0), N=(4, 0, 0), **feet(0.15, -0.05, yl=-2.45, yr=-2.50, pl=-14, pr=-10))
c.k(0.0, **A, **hands((-1.35, 0.45, -0.70), (1.35, 0.55, -0.70)))
c.k(0.6, **A, **hands((-1.45, 0.60, -0.55), (1.45, 0.40, -0.60)))
c.k(1.2, **A, **hands((-1.35, 0.45, -0.70), (1.35, 0.55, -0.70)))
c.osc("P", 0.03, 1, comp=1); c.osc("R", 1.5, 1, phase=0.25, comp=2)

# Réception amortie (0,7 s) : impact -> compression -> redressement
c = add(Clip("jump_land", 0.7, usage="Réception : amorti profond puis retour à la glisse"))
L0 = feet(0.10, -0.10)
c.k(0.00, R=(2, 0, 0), P=(0, -0.20, 0.05), W=(-4, 0, 0), N=(6, 0, 0), **feet(0.10, -0.10, yl=-2.70, yr=-2.70), **hands((-1.30, 0.45, -0.90), (1.30, 0.45, -0.90)))
c.k(0.10, R=(-12, 0, 0), P=(0, -0.80, 0.38), W=(-30, 0, 0), N=(20, 0, 0), **L0, **hands((-1.25, -0.10, -1.00), (1.25, -0.10, -1.00)))
c.k(0.22, R=(-16, 0, 0), P=(0, -1.05, 0.46), W=(-38, 0, 0), N=(26, 0, 0), **L0, **hands((-1.20, -0.30, -0.80), (1.20, -0.30, -0.80)))
c.k(0.45, R=(-8, 0, 0), P=(0, -0.55, 0.28), W=(-20, 0, 0), N=(16, 0, 0), **L0, **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))
c.k(0.70, R=(-6, 0, 0), P=(0, -0.45, 0.22), W=(-18, 0, 0), N=(16, 0, 0), **L0, **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))
c.event(0.10, "impact")

# Vrille : position groupée verticale, bras serrés (0,6 s, boucle)
c = add(Clip("jump_spin", 0.6, loop=True, usage="Pendant une vrille : corps gainé, bras serrés sur la poitrine"))
S = dict(R=(0, 0, 0), P=(0, -0.10, 0), W=(-3, 0, 0), N=(0, 0, 0), **feet(0.0, 0.0, x=0.35, yl=-2.55, yr=-2.55), **hands((-0.60, 0.30, -0.65), (0.60, 0.30, -0.65)))
c.k(0.0, **S); c.k(0.3, **{**S, "P": (0, -0.08, 0)}); c.k(0.6, **S)
c.osc("R", 1.0, 1, comp=2)

# Salto : position groupée (genoux à la poitrine) (0,8 s, boucle)
c = add(Clip("jump_flip_tuck", 0.8, loop=True, usage="Pendant un salto : position groupée, mains aux tibias"))
F = dict(R=(-8, 0, 0), P=(0, 0.15, 0.10), W=(-58, 0, 0), N=(30, 0, 0), **feet(-0.55, -0.55, x=0.45, yl=-1.55, yr=-1.55, pl=-30, pr=-30), **hands((-0.70, -1.45, -1.55), (0.70, -1.45, -1.55)))
c.k(0.0, **F); c.k(0.4, **{**F, "P": (0, 0.20, 0.10)}); c.k(0.8, **F)

# Grind sur rail ou boîte : équilibre, skis le long du rail (1,6 s, boucle)
c = add(Clip("ski_grind", 1.6, loop=True, usage="Grind rail / boîte : équilibre, bras écartés, genoux souples"))
G = dict(R=(-4, 0, 0), P=(0, -0.55, 0.20), W=(-14, 0, 0), N=(12, 0, 0), **feet(0.10, -0.10, x=0.38))
c.k(0.0, **G, **hands((-1.55, 0.15, -0.45), (1.40, 0.45, -0.35)))
c.k(0.4, **{**G, "R": (-4, 0, 4)}, **hands((-1.45, 0.45, -0.40), (1.55, 0.10, -0.45)))
c.k(0.8, **G, **hands((-1.55, 0.15, -0.45), (1.40, 0.45, -0.35)))
c.k(1.2, **{**G, "R": (-4, 0, -4)}, **hands((-1.45, 0.45, -0.40), (1.55, 0.10, -0.45)))
c.k(1.6, **G, **hands((-1.55, 0.15, -0.45), (1.40, 0.45, -0.35)))
c.osc("P", 0.04, 4, comp=1); c.osc("R", 2.0, 2, phase=0.1, comp=2)
c.event(0.0, "grind")
