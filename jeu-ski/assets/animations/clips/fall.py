"""Chute : déséquilibre, culbute, étalement, relevé."""
from author import Clip
from clips.common import feet, feet_rot, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

# 1. Déséquilibre (0,5 s) : bras en moulinet, buste qui part en arrière
c = add(Clip("fall_start", 0.5, usage="Perte d'équilibre : bras qui battent, buste vers l'arrière, pieds qui décrochent"))
c.k(0.00, R=(-6, 0, 0), P=(0, -0.45, 0.22), W=(-18, 0, 0), N=(16, 0, 0), **feet(0.10, -0.10), **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))
c.k(0.18, R=(12, 0, 4), P=(0, -0.20, -0.20), W=(14, 0, 6), N=(-10, 14, 6), **feet(0.30, -0.25, yl=-2.95, yr=-2.80, pl=8, pr=10), **hands((-1.55, 0.95, 0.30), (1.45, 0.20, 0.85)))
c.k(0.50, R=(22, 0, -6), P=(0, -0.05, -0.35), W=(20, 0, -8), N=(-14, -18, -4), **feet(0.45, -0.35, yl=-2.70, yr=-2.55, pl=14, pr=18), **hands((-1.70, 0.35, 0.55), (1.55, 1.05, 0.15)))
c.event(0.18, "slip")

# 2. Culbute (0,8 s, boucle) : corps recroquevillé ; la rotation globale est portée par le corps physique
c = add(Clip("fall_tumble", 0.8, loop=True, usage="Roulé-boulé : groupé, membres qui flottent (la rotation du corps vient de la physique)"))
T = dict(R=(-10, 0, 0), P=(0, 0.0, 0.0), W=(-42, 0, 0), N=(24, 0, 0))
c.k(0.0, **T, **feet(-0.40, -0.10, yl=-2.0, yr=-2.30, x=0.35, pl=-20, pr=-10), **hands((-0.95, -0.10, -1.30), (0.95, -0.40, -1.20)))
c.k(0.4, **{**T, "W": (-36, 0, 6)}, **feet(-0.20, -0.45, yl=-2.30, yr=-2.00, x=0.35, pl=-10, pr=-20), **hands((-1.10, -0.40, -1.15), (0.90, -0.05, -1.30)))
c.k(0.8, **T, **feet(-0.40, -0.10, yl=-2.0, yr=-2.30, x=0.35, pl=-20, pr=-10), **hands((-0.95, -0.10, -1.30), (0.95, -0.40, -1.20)))
c.osc("W", 3.0, 2, comp=2)

# 3. Étalé dans la neige (1,2 s, boucle) : le corps est couché par la physique ; respiration, bras en croix
c = add(Clip("fall_slide", 1.2, loop=True, usage="Glisse sur le dos après la chute : bras écartés, jambes tendues"))
S = dict(R=(10, 0, 0), P=(0, 0.0, 0.0), W=(8, 0, 0), N=(-6, 0, 0))
c.k(0.0, **S, **feet(-0.1, 0.0, yl=-2.75, yr=-2.85, x=0.45, pl=22, pr=18), **hands((-1.70, 0.35, 0.40), (1.65, 0.55, 0.50)))
c.k(0.6, **{**S, "N": (-8, 6, 0)}, **feet(-0.05, 0.05, yl=-2.80, yr=-2.78, x=0.45, pl=20, pr=22), **hands((-1.62, 0.55, 0.30), (1.72, 0.30, 0.55)))
c.k(1.2, **S, **feet(-0.1, 0.0, yl=-2.75, yr=-2.85, x=0.45, pl=22, pr=18), **hands((-1.70, 0.35, 0.40), (1.65, 0.55, 0.50)))
c.osc("W", 1.2, 1, comp=0)

# 4. Relevé (2,2 s) : à genoux, appui des mains, se redresse, secoue la neige, remet les skis (clic)
c = add(Clip("fall_getup", 2.2, usage="Se relever : appui sur les mains, redressement, secouer la neige, clic des skis"))
c.k(0.00, R=(-30, 0, 0), P=(0, -1.20, 0.65), W=(-55, 0, 0), N=(30, 0, 0), **feet(0.40, 0.30, yl=-2.5, yr=-2.7, x=0.45, pl=-10, pr=-30), **hands((-0.90, -1.55, -1.40), (0.90, -1.55, -1.40)))
c.k(0.55, R=(-22, 0, 0), P=(0, -1.00, 0.45), W=(-44, 0, 0), N=(26, 0, 0), **feet(0.30, 0.15, yl=-2.8, yr=-2.9, x=0.45), **hands((-0.95, -1.70, -1.30), (0.95, -1.70, -1.30)))
c.k(1.05, R=(-8, 0, 0), P=(0, -0.55, 0.25), W=(-22, 0, 0), N=(14, 0, 0), **feet(0.10, -0.10, x=0.55), **hands((-1.25, -0.55, -0.55), (1.25, -0.55, -0.55)))
c.k(1.35, R=(-2, 0, 3), P=(0, -0.30, 0.10), W=(-6, 6, 2), N=(6, -10, 0), **feet(0.05, -0.05, x=0.55), **hands((-1.30, -0.40, -0.25), (1.30, -0.30, -0.45)))   # secoue
c.k(1.55, R=(-2, 0, -3), P=(0, -0.30, 0.10), W=(-6, -6, -2), N=(6, 10, 0), **feet(0.05, -0.05, x=0.55), **hands((-1.30, -0.30, -0.45), (1.30, -0.40, -0.25)))
c.k(1.75, R=(-2, 0, 2), P=(0, -0.30, 0.10), W=(-6, 4, 2), N=(6, -6, 0), **feet(0.05, -0.05, x=0.55), **hands((-1.30, -0.40, -0.25), (1.30, -0.30, -0.45)))
c.k(2.20, R=(-6, 0, 0), P=(0, -0.45, 0.22), W=(-18, 0, 0), N=(16, 0, 0), **feet(0.10, -0.10), **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))
c.event(0.70, "stand"); c.event(1.35, "shake"); c.event(2.0, "ski_click")
