"""Clips de ski alpin : repos, poussée, glisse, tuck, virage (delta additif), chasse-neige, dérapage."""
from author import Clip, AdditiveClip
from clips.common import feet, feet_rot, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

# --- Posture de glisse de référence (mêmes valeurs dans tuck / carve : le delta additif reste cohérent) -----------------
GLIDE = dict(R=(-6, 0, 0), P=(0, -0.45, 0.22), W=(-18, 0, 0), N=(16, 0, 0), **feet(0.10, -0.10), **hands((-1.05, -0.30, -0.85), (1.05, -0.30, -0.85)))

# 1. Repos skis aux pieds : respiration, transfert de poids, regard autour (4 s, boucle)
c = add(Clip("ski_idle", 4.0, loop=True, usage="Immobile sur les skis (village, file d'attente, pause en piste)"))
c.k(0.0, R=(-3, 0, 0), P=(0, -0.28, 0.10), W=(-8, 0, 0), N=(8, 0, 0), **feet(0.05, -0.05), **hands((-1.10, -0.20, -0.45), (1.10, -0.20, -0.45)))
c.k(1.0, R=(-3, 0, 1.5), P=(-0.08, -0.29, 0.10), W=(-8, 4, 2), N=(10, -22, -3), **feet(0.05, -0.05), **hands((-1.10, -0.18, -0.45), (1.10, -0.22, -0.45)))
c.k(2.0, R=(-3, 0, 0), P=(0, -0.28, 0.10), W=(-8, 0, 0), N=(8, -8, 0), **feet(0.05, -0.05), **hands((-1.10, -0.20, -0.45), (1.10, -0.20, -0.45)))
c.k(3.0, R=(-3, 0, -1.5), P=(0.08, -0.29, 0.10), W=(-8, -4, -2), N=(10, 24, 3), **feet(0.05, -0.05), **hands((-1.10, -0.22, -0.45), (1.10, -0.18, -0.45)))
c.k(4.0, R=(-3, 0, 0), P=(0, -0.28, 0.10), W=(-8, 0, 0), N=(10, 0, 0), **feet(0.05, -0.05), **hands((-1.10, -0.20, -0.45), (1.10, -0.20, -0.45)))
c.osc("P", 0.025, 3, comp=1)          # respiration (3 cycles)
c.osc("W", 1.2, 3, phase=0.1, comp=0)
c.follow("N", "W", 0.12, 0.8, comp=1)  # la tête suit le tronc avec retard

# 2. Glisse neutre : micro-oscillations, absorption des irrégularités (2,4 s, boucle)
c = add(Clip("ski_glide", 2.4, loop=True, usage="Glisse normale (base de l'arbre de mélange)"))
c.k(0.0, **GLIDE)
c.k(1.2, **{**GLIDE, "P": (0, -0.40, 0.22)})
c.k(2.4, **GLIDE)
c.osc("P", 0.045, 2, comp=1)         # absorption verticale
c.osc("R", 1.0, 1, phase=0.2, comp=2)  # balancement latéral discret
c.osc("W", 1.6, 2, phase=0.35, comp=0)
c.osc("N", 1.3, 2, phase=0.6, comp=0)
c.osc("RHand", 0.04, 3, comp=1)
c.osc("LHand", 0.04, 3, phase=0.3, comp=1)
c.follow("N", "R", 0.10, 0.5, comp=2)

# 3. Tuck aérodynamique (1,6 s, boucle)
c = add(Clip("ski_tuck", 1.6, loop=True, usage="Position de vitesse (mélangée à la glisse selon la vitesse)"))
T = dict(R=(-24, 0, 0), P=(0, -0.95, 0.40), W=(-38, 0, 0), N=(48, 0, 0), **feet(0.20, -0.05), **hands((-0.85, -0.10, -1.15), (0.85, -0.10, -1.15)))
c.k(0.0, **T)
c.k(0.8, **{**T, "P": (0, -0.92, 0.40)})
c.k(1.6, **T)
c.osc("W", 0.8, 2, comp=0)
c.osc("R", 0.6, 1, phase=0.25, comp=2)

# 4. Poussée des bâtons : départ (1,0 s, boucle : double poussée)
c = add(Clip("ski_push", 1.0, loop=True, usage="Accélération au départ : double poussée des bâtons"))
c.k(0.00, R=(-12, 0, 0), P=(0, -0.62, 0.15), W=(-26, 0, 0), N=(18, 0, 0), **feet(0.10, -0.10), **hands((-1.05, 0.25, -1.25), (1.05, 0.25, -1.25)))   # bras tendus devant (planter)
c.k(0.22, R=(-14, 0, 0), P=(0, -0.70, 0.20), W=(-32, 0, 0), N=(20, 0, 0), **feet(0.10, -0.10), **hands((-1.05, -0.25, -0.80), (1.05, -0.25, -0.80)))
c.k(0.48, R=(-10, 0, 0), P=(0, -0.52, 0.22), W=(-18, 0, 0), N=(14, 0, 0), **feet(0.10, -0.10), **hands((-1.15, -0.70, 0.45), (1.15, -0.70, 0.45)))        # fin de poussée, bras derrière
c.k(0.75, R=(-8, 0, 0), P=(0, -0.46, 0.20), W=(-14, 0, 0), N=(14, 0, 0), **feet(0.10, -0.10), **hands((-1.10, -0.15, -0.30), (1.10, -0.15, -0.30)))
c.k(1.00, R=(-12, 0, 0), P=(0, -0.62, 0.15), W=(-26, 0, 0), N=(18, 0, 0), **feet(0.10, -0.10), **hands((-1.05, 0.25, -1.25), (1.05, 0.25, -1.25)))
c.event(0.05, "pole_plant"); c.event(0.48, "pole_release")

# 5. Virage : posture inclinée complète (sert à calculer le delta additif « ski_carve » ; virage à GAUCHE)
def carve_pose(lean):
    return dict(R=(-6, 0, 22 * lean), P=(-0.40 * lean, -0.58, 0.22), W=(-18, 0, -8 * lean), N=(16, 0, -12 * lean),
                **feet(0.10, -0.10, xl=0.55 + 0.20 * lean, xr=0.55 + 0.20 * lean, roll=24 * lean, pl=0, pr=0),
                **hands((-1.10 - 0.1 * lean, -0.20, -0.85), (1.10 - 0.1 * lean, -0.40, -0.85)))
CARVE_FULL = Clip("ski_carve_full", 2.4, loop=True, usage="(intermédiaire, non exporté) glisse en virage à gauche")
CARVE_FULL.k(0, **carve_pose(1.0)); CARVE_FULL.k(1.2, **{**carve_pose(1.0), "P": (-0.40, -0.52, 0.22)}); CARVE_FULL.k(2.4, **carve_pose(1.0))
CARVE_FULL.osc("P", 0.045, 2, comp=1); CARVE_FULL.osc("R", 1.0, 1, phase=0.2, comp=2); CARVE_FULL.osc("W", 1.6, 2, phase=0.35, comp=0); CARVE_FULL.osc("N", 1.3, 2, phase=0.6, comp=0)

# 6. Chasse-neige (1,8 s, boucle)
c = add(Clip("ski_plow", 1.8, loop=True, usage="Freinage en chasse-neige (skis en V, pointes rapprochées)"))
Pl = dict(R=(-6, 0, 0), P=(0, -0.70, 0.25), W=(-18, 0, 0), N=(16, 0, 0), **feet(0.0, 0.0, xl=0.95, xr=0.95, yaw=-26, roll=-14), **hands((-1.20, -0.05, -0.75), (1.20, -0.05, -0.75)))
c.k(0.0, **Pl); c.k(0.9, **{**Pl, "P": (0, -0.66, 0.25)}); c.k(1.8, **Pl)
c.osc("P", 0.035, 2, comp=1); c.osc("R", 1.2, 1, phase=0.1, comp=2); c.osc("W", 1.0, 2, comp=0)

# 7. Dérapage / arrêt neige (1,4 s, boucle) : skis en travers de la pente, hanches en arrière, gerbe
c = add(Clip("ski_skid", 1.4, loop=True, usage="Arrêt / dérapage : skis de travers, genoux fléchis, gerbe de neige"))
Sk = dict(R=(4, -32, -6), P=(0.10, -0.75, 0.30), W=(-6, 38, 0), N=(6, 28, 0), **feet_rot(-64, x=0.55, z=0.0, roll=-22), **hands((-1.45, 0.05, -0.30), (1.40, -0.20, -0.75)))
c.k(0.0, **Sk); c.k(0.35, **{**Sk, "P": (0.10, -0.83, 0.32), "R": (6, -34, -7)}); c.k(0.7, **Sk); c.k(1.05, **{**Sk, "P": (0.08, -0.70, 0.28)}); c.k(1.4, **Sk)
c.osc("W", 1.5, 3, comp=2); c.osc("LHand", 0.06, 2, comp=1)
c.event(0.0, "spray"); c.event(0.7, "spray")

# Virage additif (delta carve - glide, virage à gauche ; la droite est le miroir à l'exécution)
CARVE = AdditiveClip("ski_carve", CARVE_FULL, CLIPS[1], usage="Inclinaison de virage (additif, pondération continue selon le braquage ; miroir pour l'autre côté)")
CLIPS.append(CARVE)
