"""Snowboard (stance régulière : pied gauche devant ; le goofy est le miroir à l'exécution) : base, virage, dérapage, saut, grabs."""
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
def bfeet(z=0.0, y=-3.0, pitch=0.0, spread=0.0, dzl=0.0, dzr=0.0, yaw=-88):
    return feet_rot(yaw, x=0.85, z=z, y=y, pitch=pitch, spread=spread, dz_l=dzl, dz_r=dzr)

# repère du buste : bassin tourné de côté (-80°), buste et tête reviennent vers l'avant (regard dans le sens de la descente)
def bstance(P=(0, -0.38, 0.0), pitch=-4, lean=0.0, wy=50, ny=30, **extra):
    return dict(R=(pitch, -80, lean), P=P, W=(-14, wy, 0), N=(10, ny, 0), **extra)

c = board_clip("board_idle", 4.0, loop=True, usage="Immobile sur la planche")
H0 = hands((-0.95, -0.15, -1.25), (1.20, 0.05, 0.55))
c.k(0.0, **bstance(P=(0, -0.22, 0)), **bfeet(), **H0)
c.k(1.5, **bstance(P=(0.05, -0.24, 0), wy=44, ny=-2), **bfeet(), **H0)
c.k(2.6, **bstance(P=(0, -0.22, 0), wy=54, ny=48), **bfeet(), **H0)
c.k(4.0, **bstance(P=(0, -0.22, 0)), **bfeet(), **H0)
c.osc("P", 0.022, 3, comp=1); c.osc("W", 1.0, 3, comp=0); c.follow("N", "W", 0.12, 0.7, comp=1)

c = board_clip("board_glide", 2.4, loop=True, usage="Glisse neutre en snowboard (base de l'arbre de mélange)")
G = lambda p: dict(**bstance(), **bfeet(), **hands((-0.95, -0.15, -1.25), (1.25, 0.05, 0.50)))
c.k(0.0, **G(0)); c.k(1.2, **{**G(0), "P": (0, -0.34, 0)}); c.k(2.4, **G(0))
c.osc("P", 0.04, 2, comp=1); c.osc("R", 1.0, 1, phase=0.2, comp=2); c.osc("W", 1.4, 2, phase=0.3, comp=0); c.osc("RHand", 0.05, 3, comp=1)
glide = CLIPS[-1]

# virage : carre d'orteils (pitch négatif : orteils vers le bas) / de talons (pitch positif)
def edge_pose(sign):
    return dict(**bstance(P=(0.20 * sign, -0.50, 0), lean=-14 * sign, pitch=-4), **bfeet(pitch=-16 * sign), **hands((-0.95, -0.15, -1.25 - 0.25 * sign), (1.25 + 0.25 * sign, 0.15, 0.50)))
for nm, sgn in (("toe", 1), ("heel", -1)):
    cf = Clip(f"_board_{nm}_full", 2.4, loop=True, props="board")
    cf.k(0.0, **edge_pose(sgn)); cf.k(1.2, **{**edge_pose(sgn), "P": (0.20 * sgn, -0.44, 0)}); cf.k(2.4, **edge_pose(sgn))
    cf.osc("P", 0.04, 2, comp=1); cf.osc("R", 1.0, 1, phase=0.2, comp=2); cf.osc("W", 1.4, 2, phase=0.3, comp=0); cf.osc("RHand", 0.05, 3, comp=1)
    add(AdditiveClip(f"board_carve_{nm}", cf, glide, usage=f"Inclinaison de carre {'d orteils' if nm=='toe' else 'de talons'} (additif, pondération continue selon le braquage)"))

c = board_clip("board_skid", 1.4, loop=True, usage="Arrêt / dérapage de planche : planche en travers, carre de talons plantée, gerbe")
S = dict(R=(4, -12, 0), P=(0.12, -0.60, 0.15), W=(-8, 12, 0), N=(8, 8, 0), **feet(0.0, 0.0, x=0.88, pitch=16), **hands((-1.55, 0.20, -0.35), (1.55, 0.20, -0.35)))
c.k(0.0, **S); c.k(0.35, **{**S, "P": (0.12, -0.67, 0.15)}); c.k(0.7, **S); c.k(1.05, **{**S, "P": (0.12, -0.55, 0.15)}); c.k(1.4, **S)
c.osc("W", 1.2, 3, comp=2); c.event(0.0, "spray"); c.event(0.7, "spray")

c = board_clip("board_jump", 0.7, usage="Saut en snowboard : accroupi, détente, jambes qui quittent la neige")
c.k(0.00, **bstance(P=(0, -0.38, 0)), **bfeet(), **hands((-0.95, -0.15, -1.25), (1.25, 0.05, 0.50)))
c.k(0.30, **bstance(P=(0, -0.95, 0.15), pitch=-8), **bfeet(), stop=True, **hands((-0.9, -0.85, -0.10), (1.20, -0.80, 0.85)))
c.k(0.46, **bstance(P=(0, 0.02, 0), pitch=0), **bfeet(), **hands((-1.0, 0.80, -1.05), (1.35, 0.75, 0.35)))
c.k(0.70, **bstance(P=(0, -0.22, 0), pitch=2), **bfeet(y=-2.65), **hands((-1.2, 0.45, -1.0), (1.45, 0.45, 0.30)))
c.event(0.46, "leave")

c = board_clip("board_air", 1.2, loop=True, usage="En l'air en snowboard : genoux pliés, bras d'équilibre")
A = dict(**bstance(P=(0, -0.28, 0.0), pitch=2), **bfeet(y=-2.52, pitch=-3))
c.k(0.0, **A, **hands((-1.15, 0.45, -1.05), (1.45, 0.45, 0.30)))
c.k(0.6, **A, **hands((-1.30, 0.30, -0.90), (1.55, 0.58, 0.20)))
c.k(1.2, **A, **hands((-1.15, 0.45, -1.05), (1.45, 0.45, 0.30)))
c.osc("P", 0.03, 1, comp=1); c.osc("R", 1.5, 1, phase=0.25, comp=2)

c = board_clip("board_land", 0.7, usage="Réception snowboard : amorti, retour à la glisse")
c.k(0.00, **bstance(P=(0, -0.28, 0), pitch=2), **bfeet(y=-2.70), **hands((-1.15, 0.45, -1.05), (1.45, 0.45, 0.30)))
c.k(0.10, **bstance(P=(0, -0.85, 0.12), pitch=-8), **bfeet(), **hands((-1.0, -0.10, -1.15), (1.3, -0.10, 0.55)))
c.k(0.22, **bstance(P=(0, -1.0, 0.16), pitch=-10), **bfeet(), **hands((-0.95, -0.35, -1.0), (1.25, -0.30, 0.70)))
c.k(0.45, **bstance(P=(0, -0.55, 0.08), pitch=-6), **bfeet(), **hands((-0.95, -0.15, -1.2), (1.25, 0.0, 0.55)))
c.k(0.70, **bstance(), **bfeet(), **hands((-0.95, -0.15, -1.25), (1.25, 0.05, 0.50)))
c.event(0.10, "impact")

# Grind (boardslide : planche en travers du rail)
c = board_clip("board_grind", 1.6, loop=True, usage="Boardslide : planche en travers, équilibre bras écartés")
Gd = dict(R=(0, 8, 0), P=(0, -0.45, 0.0), W=(-8, -6, 0), N=(6, 8, 0), **feet(0.0, 0.0, x=0.85, pitch=0))
c.k(0.0, **Gd, **hands((-1.55, 0.25, -0.35), (1.45, 0.55, 0.10)))
c.k(0.5, **{**Gd, "R": (0, 8, 4)}, **hands((-1.45, 0.55, -0.30), (1.55, 0.20, 0.15)))
c.k(1.0, **Gd, **hands((-1.55, 0.25, -0.35), (1.45, 0.55, 0.10)))
c.k(1.35, **{**Gd, "R": (0, 8, -4)}, **hands((-1.45, 0.55, -0.30), (1.55, 0.20, 0.15)))
c.k(1.6, **Gd, **hands((-1.55, 0.25, -0.35), (1.45, 0.55, 0.10)))
c.osc("P", 0.04, 4, comp=1); c.event(0.0, "grind")

# ---- Grabs (superpositions partielles sur board_air : bras, buste, jambes) ------------------------------------------
# Planche en l'air : sous les pieds ; bord d'orteils x = +0.55, bord de talons x = -0.55 ; avant z < 0.
# La posture (hauteur du bassin, flexion du buste, remontée des pieds) est CHERCHÉE par balayage pour que la main atteigne
# réellement la planche (erreur < 4 cm) : le tuck est donc une conséquence de la cible, pas un réglage à l'œil.
import itertools, numpy as np
import author as _A

def _hand_err(py, wx, fy, pz, hand, target):
    ch = dict(R=np.array([2, -80, 0.0]), P=np.array([0, py, pz]), W=np.array([wx, 50, 0.0]), N=np.array([10, 30, 0.0]),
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
    for py, wx, fy, pz in itertools.product((-0.9, -0.7, -0.5, -0.3), (-70, -55, -40, -25), (-2.4, -2.1, -1.8, -1.5, -1.2), (0.0, 0.2, 0.35)):
        e = _hand_err(py, wx, fy, pz, hand, (tx, fy - 0.14, tz))
        score = e + 0.02 * abs(fy - prior_fy) + 0.002 * abs(wx + 45)
        if best is None or score < best[0]:
            best = (score, e, py, wx, fy, pz)
    return best

MID_OFF = lambda sx: (sx*0.9,0.5,0.0)

def grab(name, usage, hand, tx, tz, prior_fy=-1.9):
    score, e, py, wx, fy, pz = _solve_grab(hand, tx, tz, prior_fy)
    tgt = (tx, fy - 0.14, tz)
    rest = {"LHand": (-1.15, 0.45, -1.05), "RHand": (1.45, 0.45, 0.30)}[hand]
    c = Clip(name, 1.0, partial=True, props="board", usage=usage)
    base = dict(R=(2, -80, 0), P=(0, py, pz), W=(wx, 50, 0), N=(10, 30, 0), **bfeet(y=fy, pitch=-3))
    c.k(0.0, **{**base, "P": (0, -0.28, 0.0), "W": (-14, 50, 0), **bfeet(y=-2.52, pitch=-3)}, **{hand: rest})
    sx = -1 if hand == "LHand" else 1
    mid = tuple((a + t) / 2 + o for a, t, o in zip(rest, tgt, MID_OFF(sx)))
    c.k(0.12, **{**base, "P": (0, (py - 0.28) / 2, pz / 2), "W": ((wx - 14) / 2, 50, 0), **bfeet(y=(fy - 2.52) / 2, pitch=-3)}, **{hand: mid})
    c.k(0.24, **base, **{hand: tgt})
    c.k(0.76, **base, **{hand: tgt})
    c.k(0.88, **{**base, "P": (0, (py - 0.28) / 2, pz / 2), "W": ((wx - 14) / 2, 50, 0), **bfeet(y=(fy - 2.52) / 2, pitch=-3)}, **{hand: mid})
    c.k(1.0, **{**base, "P": (0, -0.28, 0.0), "W": (-14, 50, 0), **bfeet(y=-2.52, pitch=-3)}, **{hand: rest})
    c.event(0.24, "grab"); c.event(0.76, "release")
    c.grab_error = e
    add(c)
    return c

grab("grab_mute", "Mute : main avant sur le bord d'orteils, entre les pieds", "LHand", 0.52, -0.45)
grab("grab_indy", "Indy : main arrière sur le bord d'orteils, entre les pieds", "RHand", 0.52, 0.45)
grab("grab_nose", "Nose : main avant sur la pointe de la planche", "LHand", 0.0, -1.45, prior_fy=-1.6)
grab("grab_tail", "Tail : main arrière sur la queue de la planche", "RHand", 0.0, 1.45, prior_fy=-1.6)
grab("grab_melon", "Melon : main avant sur le bord de talons, entre les pieds", "LHand", -0.52, -0.45)
