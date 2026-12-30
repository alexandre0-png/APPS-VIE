"""Clips à pied : repos, marche, course (avec ou sans skis sur l'épaule), chaussage / déchaussage."""
from author import Clip
from clips.common import feet, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

X = 0.28  # demi-écartement des pieds à pied
HANG_L, HANG_R = (-1.30, -0.85, 0.05), (1.30, -0.85, 0.05)
STAND = dict(R=(0, 0, 0), P=(0, 0, 0), W=(0, 0, 0), N=(0, 0, 0))

def fh(**kw):
    return feet(x=X, **kw)

# 1. Repos à pied : respiration, transfert de poids, regard autour (5 s, boucle)
c = add(Clip("foot_idle", 5.0, loop=True, usage="Immobile à pied (village, attente)", props="none"))
c.k(0.0, **STAND, **fh(), **hands(HANG_L, HANG_R))
c.k(1.25, R=(0, 0, 1.2), P=(-0.06, -0.01, 0), W=(0, 3, 1.5), N=(2, -24, -2), **fh(yr=-3.0), **hands((-1.30, -0.84, 0.05), (1.32, -0.86, 0.0)))
c.k(2.5, R=(0, 0, 0), P=(0, 0, 0), W=(0, 0, 0), N=(3, -6, 0), **fh(), **hands(HANG_L, HANG_R))
c.k(3.75, R=(0, 0, -1.2), P=(0.06, -0.01, 0), W=(0, -3, -1.5), N=(2, 26, 2), **fh(), **hands((-1.32, -0.86, 0.0), (1.30, -0.84, 0.05)))
c.k(5.0, **STAND, **fh(), **hands(HANG_L, HANG_R))
c.osc("P", 0.02, 4, comp=1); c.osc("W", 0.8, 4, phase=0.1, comp=0); c.follow("N", "W", 0.14, 0.8, comp=1)

def gait(name, dur, stride, lift, bob, lean, arm, usage, skis=False):
    """Cycle de marche/course : 5 phases. contact (L devant), appui, poussée, passage, contact. Le pied D est déphasé d'une demi-période."""
    c = add(Clip(name, dur, loop=True, usage=usage, props="none"))
    def foot(t):
        # (z, y, pitch) du pied gauche à la phase t (0..1) ; avant = -z
        keys = [(0.0, -stride, 0.0, 12), (0.30, 0.0, 0.0, 0), (0.55, stride, 0.0, -18), (0.78, 0.0, lift, -4), (1.0, -stride, 0.0, 12)]
        for (t0, z0, y0, p0), (t1, z1, y1, p1) in zip(keys, keys[1:]):
            if t0 <= t <= t1:
                u = (t - t0) / (t1 - t0)
                return z0 + (z1 - z0) * u, y0 + (y1 - y0) * u, p0 + (p1 - p0) * u
        return -stride, 0.0, 12
    for i in range(0, 9):
        ph = i / 8
        zl, yl, pl = foot(ph); zr, yr, pr = foot((ph + 0.5) % 1.0)
        # appuis : léger lissage par les clés Catmull-Rom ; hauteur de pied au-dessus du sol y=-3
        sway = 0.07 * (1 if ph in (0.0, 1.0) else 0)
        bobv = bob * (1 - abs(((ph * 2) % 1) - 0.5) * 2) - bob * 0.5
        swing = arm * (zl / stride)  # amplitude bras opposée à la jambe
        hl = (-1.25, -0.80 + 0.0, 0.05 + swing * 0.9)
        hr = (1.25, -0.80, 0.05 - swing * 0.9)
        if skis:
            hr = (0.95, 0.55 + 0.05 * bobv, 0.0)  # main droite sur les skis portés à l'épaule
            hl = (-1.25, -0.80, 0.05 + swing * 0.9)
        c.k(ph * dur, R=(-lean, -6 * (zl / stride), 0), P=(0.04 * (zl / stride), -0.05 + bobv, 0.0), W=(-lean * 0.6, 8 * (zl / stride), 0),
            N=(lean * 0.5, -4 * (zl / stride), 0), **feet(zl=zl, zr=zr, yl=-3 + yl, yr=-3 + yr, x=X, pl=pl, pr=pr), **hands(hl, hr))
    c.event(0.0, "step_l"); c.event(dur / 2, "step_r")
    return c

gait("foot_walk", 1.0, 0.55, 0.45, 0.10, 3, 0.45, "Marche à pied (vitesse de référence 7 studs/s)")
gait("foot_run", 0.62, 0.95, 0.85, 0.22, 12, 0.85, "Course à pied (vitesse de référence 15 studs/s)")
gait("foot_walk_skis", 1.0, 0.50, 0.40, 0.10, 4, 0.30, "Marche avec les skis sur l'épaule droite", skis=True)
gait("foot_run_skis", 0.66, 0.85, 0.75, 0.20, 12, 0.60, "Course avec les skis sur l'épaule droite", skis=True)

# 1bis. Patinage sur glace (patinoire du village) : poussée latérale d'un pied, glisse longue sur l'autre, retour du pied près de la glace.
# Buste penché, poids au-dessus du pied porteur, bras en balancier opposé. 1,6 s = une poussée de chaque côté ; référence 11 studs/s.
c = add(Clip("foot_skate", 1.6, loop=True, usage="Patinage sur glace : poussées latérales alternées (vitesse de référence 11 studs/s)", props="none"))
def skate_key(t, s, sway, dip, turn, out, back, lift, pitch, swing):
    """s = +1 : le pied gauche pousse (glisse sur le droit) ; s = -1 : l'inverse. Pied qui pousse : écarté de `out`, reculé de `back`,
    levé de `lift`, pointe vers l'extérieur ; l'autre reste sous le bassin."""
    y = -3.0
    push = lambda side: (side * (0.24 + out), y + lift, back, pitch, -side * 20 * min(1.0, out / 0.5), 0.0)
    glide = lambda side: (side * 0.22, y, -0.14, 0.0, 0.0, 0.0)
    F = dict(LF=push(-1), RF=glide(1)) if s > 0 else dict(LF=glide(-1), RF=push(1))
    c.k(t, R=(-12, -5 * turn * s, -9 * sway * s), P=(sway * s, -0.34 + dip, 0.10), W=(-14, 9 * turn * s, 6 * sway * s), N=(17, -4 * turn * s, 0),
        **F, **hands((-1.22, -0.72, 0.0 + 0.55 * swing * s), (1.22, -0.72, 0.0 - 0.55 * swing * s)))
for t0, s0 in ((0.0, 1), (0.8, -1)):
    skate_key(t0, s0, 0.00, 0.00, 0.0, 0.06, 0.02, 0.00, 0, 0.0)
    skate_key(t0 + 0.24, s0, 0.17, -0.06, 0.8, 0.40, 0.28, 0.00, -5, 0.8)
    skate_key(t0 + 0.42, s0, 0.24, 0.05, 1.0, 0.66, 0.55, 0.10, -18, 1.0)
    skate_key(t0 + 0.62, s0, 0.16, 0.06, 0.5, 0.28, 0.42, 0.22, -12, 0.5)
skate_key(1.6, 1, 0.00, 0.00, 0.0, 0.06, 0.02, 0.00, 0, 0.0)
c.event(0.24, "skate_l"); c.event(1.04, "skate_r")

# 2. Chaussage : se pencher, poser le pied, clic, se redresser (1,6 s)
c = add(Clip("don_skis", 1.6, usage="Mettre les skis : penché, clic de fixation, retour debout", props="none"))
c.k(0.00, **STAND, **fh(), **hands(HANG_L, HANG_R))
c.k(0.35, R=(-18, 0, 0), P=(0, -0.55, 0.35), W=(-48, 0, 0), N=(30, 0, 0), **fh(), **hands((-0.45, -1.55, -0.95), (0.45, -1.55, -0.95)))
c.k(0.60, R=(-20, 0, 0), P=(0, -0.60, 0.40), W=(-54, 0, 0), N=(30, 0, 0), **fh(), **hands((-0.40, -1.75, -1.05), (0.60, -1.75, -1.05)))
c.k(0.90, R=(-18, 0, 0), P=(0, -0.55, 0.35), W=(-48, 0, 0), N=(30, 0, 0), **fh(), **hands((-0.60, -1.60, -0.95), (0.40, -1.60, -0.95)))
c.k(1.25, R=(-4, 0, 0), P=(0, -0.20, 0.10), W=(-14, 0, 0), N=(12, 0, 0), **fh(), **hands((-1.1, -0.70, -0.40), (1.1, -0.70, -0.40)))
c.k(1.60, **STAND, **fh(), **hands(HANG_L, HANG_R))
c.event(0.60, "click_l"); c.event(0.90, "click_r")

# 3. Déchaussage : appui sur un pied, geste vers la fixation (1,4 s)
c = add(Clip("doff_skis", 1.4, usage="Enlever les skis : appui, déclic, soulèvement", props="none"))
c.k(0.00, R=(-4, 0, 0), P=(0, -0.28, 0.10), W=(-8, 0, 0), N=(8, 0, 0), **fh(), **hands((-1.10, -0.20, -0.45), (1.10, -0.20, -0.45)))
c.k(0.40, R=(-16, 0, 0), P=(0, -0.55, 0.35), W=(-44, 0, 0), N=(28, 0, 0), **fh(), **hands((-0.45, -1.55, -0.95), (0.45, -1.55, -0.95)))
c.k(0.70, R=(-16, 0, 0), P=(0, -0.55, 0.35), W=(-44, 0, 0), N=(28, 0, 0), **fh(), **hands((-0.50, -1.70, -1.00), (0.50, -1.70, -1.00)))
c.k(1.40, **STAND, **fh(), **hands(HANG_L, HANG_R))
c.event(0.50, "release")
