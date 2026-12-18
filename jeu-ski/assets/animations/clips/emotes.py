"""Emotes (durées identiques à Config/Emotes.Defs)."""
from author import Clip
from clips.common import feet, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

X = 0.28
S0 = dict(R=(0, 0, 0), P=(0, 0, 0), W=(0, 0, 0), N=(0, 0, 0))
HG = ((-1.30, -0.85, 0.05), (1.30, -0.85, 0.05))

def ft(**kw):
    return feet(x=X, **kw)

# Salut : la main droite se lève et ondule (2,4 s)
c = add(Clip("emote_wave", 2.4, usage="Salut de la main", props="none"))
c.k(0.0, **S0, **ft(), **hands(*HG))
c.k(0.35, R=(0, 0, 1), P=(0, 0, 0), W=(0, -4, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (1.35, 1.35, -0.20)))
c.k(0.65, R=(0, 0, 1), P=(0, 0, 0), W=(0, -4, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (1.05, 1.45, -0.20)))
c.k(0.95, R=(0, 0, 1), P=(0, 0, 0), W=(0, -4, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (1.60, 1.40, -0.20)))
c.k(1.25, R=(0, 0, 1), P=(0, 0, 0), W=(0, -4, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (1.05, 1.45, -0.20)))
c.k(1.55, R=(0, 0, 1), P=(0, 0, 0), W=(0, -4, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (1.60, 1.40, -0.20)))
c.k(1.85, R=(0, 0, 1), P=(0, 0, 0), W=(0, -4, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (1.35, 1.35, -0.20)))
c.k(2.4, **S0, **ft(), **hands(*HG))

# Joie : saut sur place, bras en V (2,6 s)
c = add(Clip("emote_cheer", 2.6, usage="Cri de joie : sautillements, bras en V", props="none"))
c.k(0.0, **S0, **ft(), **hands(*HG))
c.k(0.30, R=(-4, 0, 0), P=(0, -0.45, 0.10), W=(-10, 0, 0), N=(8, 0, 0), **ft(), **hands((-1.10, -0.60, 0.30), (1.10, -0.60, 0.30)))
c.k(0.55, R=(2, 0, 0), P=(0, 0.35, 0.0), W=(4, 0, 0), N=(-8, 0, 0), **ft(yl=-2.55, yr=-2.55), **hands((-1.25, 1.65, -0.15), (1.25, 1.65, -0.15)))
c.k(0.85, R=(-4, 0, 0), P=(0, -0.45, 0.10), W=(-10, 0, 0), N=(8, 0, 0), **ft(), **hands((-1.10, -0.60, 0.30), (1.10, -0.60, 0.30)))
c.k(1.10, R=(2, 0, 0), P=(0, 0.35, 0.0), W=(4, 0, 0), N=(-8, 0, 0), **ft(yl=-2.55, yr=-2.55), **hands((-1.25, 1.65, -0.15), (1.25, 1.65, -0.15)))
c.k(1.40, R=(-4, 0, 0), P=(0, -0.45, 0.10), W=(-10, 0, 0), N=(8, 0, 0), **ft(), **hands((-1.10, -0.60, 0.30), (1.10, -0.60, 0.30)))
c.k(1.80, R=(0, 0, 0), P=(0, 0.05, 0), W=(2, 0, 0), N=(-6, 0, 0), **ft(), **hands((-1.30, 1.45, -0.20), (1.30, 1.45, -0.20)))
c.k(2.6, **S0, **ft(), **hands(*HG))

# Révérence (2,2 s)
c = add(Clip("emote_bow", 2.2, usage="Révérence : buste incliné, bras devant", props="none"))
c.k(0.0, **S0, **ft(), **hands(*HG))
c.k(0.60, R=(-6, 0, 0), P=(0, -0.10, 0.12), W=(-52, 0, 0), N=(16, 0, 0), **ft(), **hands((-0.60, -0.90, -1.05), (0.60, -0.90, -1.05)))
c.k(1.40, R=(-6, 0, 0), P=(0, -0.10, 0.12), W=(-52, 0, 0), N=(16, 0, 0), **ft(), **hands((-0.60, -0.90, -1.05), (0.60, -0.90, -1.05)))
c.k(2.2, **S0, **ft(), **hands(*HG))

# Ange de neige (4,0 s) : allongé sur le dos (la physique place le corps), bras et jambes balaient
c = add(Clip("emote_snowangel", 4.0, usage="Ange de neige : bras et jambes balayent la neige", props="none"))
B = dict(R=(80, 0, 0), P=(0, -2.15, 0.0), W=(0, 0, 0), N=(-10, 0, 0))
def ang(a, l):
    return dict(**B, **feet(0.0, 0.0, x=0.28 + l, yl=-3.0, yr=-3.0), **hands((-0.9 - a, -2.45, 0.9), (0.9 + a, -2.45, 0.9)))
c.k(0.0, **S0, **ft(), **hands(*HG))
c.k(0.7, **ang(0.0, 0.0))
c.k(1.4, **ang(0.6, 0.25)); c.k(2.0, **ang(0.0, 0.0)); c.k(2.6, **ang(0.6, 0.25)); c.k(3.1, **ang(0.0, 0.0))
c.k(4.0, **S0, **ft(), **hands(*HG))

# Danse (4,2 s)
c = add(Clip("emote_dance", 4.2, usage="Danse : hanches et bras en rythme", props="none"))
c.k(0.0, **S0, **ft(), **hands(*HG))
for i, t in enumerate((0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5)):
    s = 1 if i % 2 == 0 else -1
    c.k(t, R=(0, 8 * s, 4 * s), P=(0.14 * s, -0.20 + 0.08 * (i % 2), 0), W=(-4, -12 * s, -4 * s), N=(2, 10 * s, 0),
        **ft(yl=-3.0 + (0.18 if s > 0 else 0), yr=-3.0 + (0.18 if s < 0 else 0)),
        **hands((-1.15, 0.85 if s > 0 else 0.35, -0.35), (1.15, 0.35 if s > 0 else 0.85, -0.35)))
c.k(4.2, **S0, **ft(), **hands(*HG))

# Salto arrière (1,25 s) : la rotation globale est portée par le corps ; ici, groupé puis tendu
c = add(Clip("emote_flip", 1.25, usage="Salto : impulsion, groupé, ouverture à la réception", props="none"))
c.k(0.00, **S0, **ft(), **hands(*HG))
c.k(0.20, R=(-6, 0, 0), P=(0, -0.60, 0.20), W=(-22, 0, 0), N=(12, 0, 0), **ft(), **hands((-1.10, -0.80, 0.55), (1.10, -0.80, 0.55)))
c.k(0.32, R=(-3, 0, 0), P=(0, -0.20, 0.10), W=(-12, 0, 0), N=(6, 0, 0), **ft(yl=-2.8, yr=-2.8), **hands((-1.60, 0.45, 0.20), (1.60, 0.45, 0.20)))
c.k(0.45, R=(0, 0, 0), P=(0, 0.20, 0.0), W=(-4, 0, 0), N=(0, 0, 0), **ft(yl=-2.4, yr=-2.4), **hands((-1.25, 1.55, -0.15), (1.25, 1.55, -0.15)))
c.k(0.70, R=(-8, 0, 0), P=(0, 0.15, 0.10), W=(-58, 0, 0), N=(30, 0, 0), **feet(-0.55, -0.55, x=0.45, yl=-1.55, yr=-1.55, pl=-30, pr=-30), **hands((-0.70, -1.45, -1.55), (0.70, -1.45, -1.55)))
c.k(1.00, R=(0, 0, 0), P=(0, 0.0, 0.0), W=(-4, 0, 0), N=(0, 0, 0), **ft(yl=-2.7, yr=-2.7), **hands((-1.25, 0.95, -0.15), (1.25, 0.95, -0.15)))
c.k(1.25, **S0, **ft(), **hands(*HG))
c.event(0.30, "leave"); c.event(1.00, "impact")

# Trinquer (3,0 s) : la main droite porte la tasse, se lève, tchin, boit
for nm, usage in (("emote_s1_toast", "Trinquer : tasse levée, tchin, une gorgée"), ("emote_vip", "Geste VIP : tasse levée, hochement de tête, gorgée")):
    c = add(Clip(nm, 3.0, usage=usage, props="none"))
    c.k(0.0, **S0, **ft(), **hands(*HG))
    c.k(0.55, R=(0, 0, 1), P=(0, 0, 0), W=(-2, -6, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (0.85, 0.55, -1.00)))
    c.k(1.00, R=(0, 0, 1), P=(0, 0, 0), W=(-2, -6, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (0.95, 1.05, -1.05)))
    c.k(1.25, R=(0, 0, 1), P=(0, 0, 0), W=(-2, -6, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (0.80, 0.95, -1.05)))
    c.k(1.55, R=(0, 0, 1), P=(0, 0, 0), W=(-2, -6, 0), N=(0, 10, 0), **ft(), **hands(HG[0], (0.95, 1.05, -1.05)))
    c.k(2.00, R=(-4, 0, 1), P=(0, 0, 0), W=(-6, -4, 0), N=(-14, 6, 0), **ft(), **hands(HG[0], (0.35, 0.95, -0.95)))
    c.k(2.40, R=(0, 0, 1), P=(0, 0, 0), W=(-2, -6, 0), N=(0, 8, 0), **ft(), **hands(HG[0], (0.85, 0.55, -1.00)))
    c.k(3.0, **S0, **ft(), **hands(*HG))
    c.event(1.25, "clink") if nm == "emote_s1_toast" else c.event(1.25, "nod")
