"""Snowboard (stance régulière : pied gauche devant ; le goofy et le switch sont le miroir à l'exécution) : base, virage, dérapage, saut, grabs.
REPÈRE : la HumanoidRootPart d'un snowboardeur est déjà de profil (SnowboardController.bodyYaw) et la planche est soudée le long de son axe X.
Dans tous ces clips : pointe de la planche et sens de la descente = -X, orteils = -Z, pieds à x = ±0,85 sur les fixations, z = 0."""
from author import Clip, AdditiveClip
from clips.common import feet, feet_rot, hands

CLIPS = []

def add(c):
    CLIPS.append(c)
    return c

def B(**kw):
    return Clip(**kw, props="board") if False else None

def board_clip(name, dur, **kw):
    return add(Clip(name, dur, props="board", **kw))

BF = dict(x=0.85)  # demi-écart des pieds sur la planche (le long de l'axe de la planche)
def bfeet(z=0.0, y=-3.0, pitch=0.0, spread=0.0, dzl=0.0, dzr=0.0, yaw=2):
    return feet_rot(yaw, x=0.85, z=z, y=y, pitch=pitch, spread=spread, dz_l=dzl, dz_r=dzr)

# bassin de profil (10° d'ouverture), buste puis tête tournés vers la pointe (-X) : 10 + 50 + 30 = regard dans le sens de la descente.
# pitch : bascule le long de la planche (négatif = vers la pointe) ; lean : vers les orteils (négatif) ou les talons (positif).
def bstance(P=(0.0, -0.38, 0), pitch=-4, lean=0.0, wy=50, ny=30, **extra):
    return dict(R=(lean, 10, -pitch), P=P, W=(-14, wy, 0), N=(10, ny, 0), **extra)

c = board_clip("board_idle", 4.0, loop=True, usage="Immobile sur la planche")
def prof(l, r):
    """mains données dans le repère de la descente (-Z = vers la pointe, +X = côté orteils) -> repère de la racine de profil"""
    return hands((l[2], l[1], -l[0]), (r[2], r[1], -r[0]))
H0 = prof((-0.95, -0.15, -1.25), (1.20, 0.05, 0.55))
c.k(0.0, **bstance(P=(0, -0.22, 0)), **bfeet(), **H0)
c.k(1.5, **bstance(P=(0, -0.24, -0.05), wy=44, ny=-2), **bfeet(), **H0)
c.k(2.6, **bstance(P=(0, -0.22, 0), wy=54, ny=48), **bfeet(), **H0)
c.k(4.0, **bstance(P=(0, -0.22, 0)), **bfeet(), **H0)
c.osc("P", 0.022, 3, comp=1); c.osc("W", 1.0, 3, comp=0); c.follow("N", "W", 0.12, 0.7, comp=1)

c = board_clip("board_glide", 2.4, loop=True, usage="Glisse neutre en snowboard (base de l'arbre de mélange)")
G = lambda p: dict(**bstance(), **bfeet(), **prof((-0.95, -0.15, -1.25), (1.25, 0.05, 0.50)))
c.k(0.0, **G(0)); c.k(1.2, **{**G(0), "P": (0, -0.34, 0)}); c.k(2.4, **G(0))
c.osc("P", 0.04, 2, comp=1); c.osc("R", 1.0, 1, phase=0.2, comp=0); c.osc("W", 1.4, 2, phase=0.3, comp=0); c.osc("RHand", 0.05, 3, comp=1)
glide = CLIPS[-1]

# virage : carre d'orteils (pitch négatif : orteils vers le bas) / de talons (pitch positif)
def edge_pose(sign):
    return dict(**bstance(P=(0, -0.50, -0.20 * sign), lean=-14 * sign, pitch=-4), **bfeet(), **prof((-0.95, -0.15, -1.25 - 0.25 * sign), (1.25 + 0.25 * sign, 0.15, 0.50)))
for nm, sgn in (("toe", 1), ("heel", -1)):
    cf = Clip(f"_board_{nm}_full", 2.4, loop=True, props="board")
    cf.k(0.0, **edge_pose(sgn)); cf.k(1.2, **{**edge_pose(sgn), "P": (0, -0.44, -0.20 * sgn)}); cf.k(2.4, **edge_pose(sgn))
    cf.osc("P", 0.04, 2, comp=1); cf.osc("R", 1.0, 1, phase=0.2, comp=0); cf.osc("W", 1.4, 2, phase=0.3, comp=0); cf.osc("RHand", 0.05, 3, comp=1)
    add(AdditiveClip(f"board_carve_{nm}", cf, glide, usage=f"Inclinaison de carre {'d orteils' if nm=='toe' else 'de talons'} (additif, pondération continue selon le braquage)"))

c = board_clip("board_skid", 1.4, loop=True, usage="Arrêt / dérapage de planche : planche en travers, carre de talons plantée, gerbe")
S = dict(R=(4, -12, 0), P=(0.12, -0.60, 0.15), W=(-8, 12, 0), N=(8, 8, 0), **feet(0.0, 0.0, x=0.88, pitch=16), **hands((-1.55, 0.20, -0.35), (1.55, 0.20, -0.35)))
c.k(0.0, **S); c.k(0.35, **{**S, "P": (0.12, -0.67, 0.15)}); c.k(0.7, **S); c.k(1.05, **{**S, "P": (0.12, -0.55, 0.15)}); c.k(1.4, **S)
c.osc("W", 1.2, 3, comp=2); c.event(0.0, "spray"); c.event(0.7, "spray")

c = board_clip("board_jump", 0.7, usage="Saut en snowboard : accroupi, détente, jambes qui quittent la neige")
c.k(0.00, **bstance(P=(0, -0.38, 0)), **bfeet(), **prof((-0.95, -0.15, -1.25), (1.25, 0.05, 0.50)))
c.k(0.30, **bstance(P=(0.15, -0.95, 0), pitch=-8), **bfeet(), stop=True, **prof((-0.9, -0.85, -0.10), (1.20, -0.80, 0.85)))
c.k(0.46, **bstance(P=(0, 0.02, 0), pitch=0), **bfeet(), **prof((-1.0, 0.80, -1.05), (1.35, 0.75, 0.35)))
c.k(0.70, **bstance(P=(0, -0.22, 0), pitch=2), **bfeet(y=-2.82), **prof((-1.2, 0.45, -1.0), (1.45, 0.45, 0.30)))
c.event(0.46, "leave")

c = board_clip("board_air", 1.2, loop=True, usage="En l'air en snowboard : genoux pliés, bras d'équilibre")
A = dict(**bstance(P=(0.0, -0.28, 0), pitch=2), **bfeet(y=-2.82, pitch=0))
c.k(0.0, **A, **prof((-1.15, 0.45, -1.05), (1.45, 0.45, 0.30)))
c.k(0.6, **A, **prof((-1.30, 0.30, -0.90), (1.55, 0.58, 0.20)))
c.k(1.2, **A, **prof((-1.15, 0.45, -1.05), (1.45, 0.45, 0.30)))
c.osc("P", 0.03, 1, comp=1); c.osc("R", 1.5, 1, phase=0.25, comp=2)

c = board_clip("board_land", 0.7, usage="Réception snowboard : amorti, retour à la glisse")
c.k(0.00, **bstance(P=(0, -0.28, 0), pitch=2), **bfeet(y=-2.82), **prof((-1.15, 0.45, -1.05), (1.45, 0.45, 0.30)))
c.k(0.10, **bstance(P=(0.12, -0.85, 0), pitch=-8), **bfeet(), **prof((-1.0, -0.10, -1.15), (1.3, -0.10, 0.55)))
c.k(0.22, **bstance(P=(0.16, -1.0, 0), pitch=-10), **bfeet(), **prof((-0.95, -0.35, -1.0), (1.25, -0.30, 0.70)))
c.k(0.45, **bstance(P=(0.08, -0.55, 0), pitch=-6), **bfeet(), **prof((-0.95, -0.15, -1.2), (1.25, 0.0, 0.55)))
c.k(0.70, **bstance(), **bfeet(), **prof((-0.95, -0.15, -1.25), (1.25, 0.05, 0.50)))
c.event(0.10, "impact")

# Grind (boardslide : planche en travers du rail)
c = board_clip("board_grind", 1.6, loop=True, usage="Boardslide : planche en travers, équilibre bras écartés")
Gd = dict(R=(0, 8, 0), P=(0, -0.45, 0.0), W=(-8, 24, 0), N=(6, 50, 0), **feet(0.0, 0.0, x=0.85, pitch=0))
c.k(0.0, **Gd, **hands((-1.55, 0.25, -0.35), (1.45, 0.55, 0.10)))
c.k(0.5, **{**Gd, "R": (0, 8, 4)}, **hands((-1.45, 0.55, -0.30), (1.55, 0.20, 0.15)))
c.k(1.0, **Gd, **hands((-1.55, 0.25, -0.35), (1.45, 0.55, 0.10)))
c.k(1.35, **{**Gd, "R": (0, 8, -4)}, **hands((-1.45, 0.55, -0.30), (1.55, 0.20, 0.15)))
c.k(1.6, **Gd, **hands((-1.55, 0.25, -0.35), (1.45, 0.55, 0.10)))
c.osc("P", 0.04, 4, comp=1); c.event(0.0, "grind")

# ---- Grabs (superpositions partielles sur board_air : bras, buste, jambes) ------------------------------------------
# Planche en l'air : sous les pieds ; soudée à la racine, son dessus est à y = -2,82 : les pieds y restent.
# Bord d'orteils z = -0.52, bord de talons z = +0.52 ; pointe x < 0.
# La posture (hauteur du bassin, flexion du buste, remontée des pieds) est CHERCHÉE par balayage pour que la main atteigne
# réellement la planche (erreur < 4 cm) : le tuck est donc une conséquence de la cible, pas un réglage à l'œil.
import itertools, numpy as np
import author as _A

def _hand_err(py, wx, fy, pz, wy, wz, hand, target):
    ch = dict(R=np.array([0, 10, -2.0]), P=np.array([pz, py, 0]), W=np.array([wx, wy, wz]), N=np.array([10, 80 - wy, 0.0]),
              **{k: np.array(v, float) for k, v in bfeet(y=fy).items()})
    ch[hand] = np.array(target, float)
    qs, rp = _A.solve_frame(ch)
    import r15
    Q = {j: qs[i] for i, j in enumerate(r15.JOINTS)}
    jf = r15.joint_frames(Q, rp)
    j = "LW" if hand == "LHand" else "RW"
    return float(np.linalg.norm(jf[j][:3, 3] - np.array(target)))

def _solve_grab(hand, tx, tz, prior_fy):
    best = None
    for py, wx, fy, pz, wy, wz in itertools.product((-1.15, -1.0, -0.85, -0.7, -0.5), (-85, -70, -55, -40, -25), (-2.82,), (-0.35, 0.0, 0.35), (-10, 20, 50, 75), (-35, 0, 35)):
        e = _hand_err(py, wx, fy, pz, wy, wz, hand, (tx, fy + GRAB_Y, tz))
        score = e + 0.02 * abs(fy - prior_fy) + 0.002 * abs(wx + 45) + 0.002 * abs(wy - 50) + 0.001 * abs(wz) + 0.05 * abs(py + 0.7)
        if best is None or score < best[0]:
            best = (score, e, py, wx, fy, pz, wy, wz)
    return best

GRAB_Y = 0.10  # poignet au-dessus du bord : la main (0,3 de haut) le recouvre
MID_OFF = lambda sx: (0.0, 0.5, -0.9)  # la main passe DEVANT les genoux

def grab(name, usage, hand, tx, tz, prior_fy=-2.82):
    score, e, py, wx, fy, pz, wy, wz = _solve_grab(hand, tx, tz, prior_fy)
    tgt = (tx, fy + GRAB_Y, tz)
    rest = {"LHand": (-1.05, 0.45, 1.15), "RHand": (0.30, 0.45, -1.45)}[hand]
    c = Clip(name, 1.0, partial=True, props="board", usage=usage)
    base = dict(R=(0, 10, -2), P=(pz, py, 0), W=(wx, wy, wz), N=(10, 80 - wy, 0), **bfeet(y=fy, pitch=0))
    c.k(0.0, **{**base, "P": (0, -0.28, 0.0), "W": (-14, 50, 0), **bfeet(y=-2.82, pitch=0)}, **{hand: rest})
    sx = -1 if hand == "LHand" else 1
    mid = tuple((a + t) / 2 + o for a, t, o in zip(rest, tgt, MID_OFF(sx)))
    c.k(0.12, **{**base, "P": (pz / 2, (py - 0.28) / 2, 0), "W": ((wx - 14) / 2, (wy + 50) / 2, wz / 2), **bfeet(y=(fy - 2.82) / 2, pitch=0)}, **{hand: mid})
    c.k(0.24, **base, **{hand: tgt})
    c.k(0.76, **base, **{hand: tgt})
    c.k(0.88, **{**base, "P": (pz / 2, (py - 0.28) / 2, 0), "W": ((wx - 14) / 2, (wy + 50) / 2, wz / 2), **bfeet(y=(fy - 2.82) / 2, pitch=0)}, **{hand: mid})
    c.k(1.0, **{**base, "P": (0, -0.28, 0.0), "W": (-14, 50, 0), **bfeet(y=-2.82, pitch=0)}, **{hand: rest})
    c.event(0.24, "grab"); c.event(0.76, "release")
    c.grab_error = e
    print(f"  {name} : écart main-planche {e:.3f} stud (bassin {py}, buste {wx} {wy} {wz}, {pz})")
    add(c)
    return c

grab("grab_mute", "Mute : main avant sur le bord d'orteils, entre les pieds", "LHand", -0.45, -0.52)
grab("grab_indy", "Indy : main arrière sur le bord d'orteils, entre les pieds", "RHand", 0.45, -0.52)
grab("grab_nose", "Nose : main avant sur la pointe de la planche", "LHand", -1.55, -0.40, prior_fy=-2.82)
grab("grab_tail", "Tail : main arrière sur la queue de la planche", "RHand", 1.55, -0.40, prior_fy=-2.82)
grab("grab_melon", "Melon : main avant sur le bord de talons, entre les pieds", "LHand", -0.45, 0.62)
