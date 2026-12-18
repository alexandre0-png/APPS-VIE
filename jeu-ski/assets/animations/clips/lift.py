"""Télésiège : assis, regard autour, pieds qui se balancent, bâtons sur les genoux."""
from author import Clip
from clips.common import feet, hands

CLIPS = []
c = Clip("lift_sit", 6.0, loop=True, usage="Assis sur le télésiège : regarde autour, jambes qui se balancent, bâtons sur les genoux", props="skinopole")
CLIPS.append(c)
# assis : bassin abaissé, jambes tendues vers l'avant, genoux ~ 100°
SIT = dict(R=(3, 0, 0), P=(0, -1.55, 0.55), W=(-4, 0, 0), N=(4, 0, 0))
def seat(sway, ly, ry, look, hl, hr):
    return dict(**SIT, **feet(-1.15 + sway, -1.15 - sway, yl=-3.0 + 0.55 + ly, yr=-3.0 + 0.55 + ry, x=0.45, pl=-24, pr=-24), **hands(hl, hr))
HL, HR = (-0.75, -1.05, -0.95), (0.75, -1.05, -0.95)
c.k(0.0, **seat(0.00, 0.00, 0.00, 0, HL, HR))
c.k(1.5, **{**seat(0.12, 0.08, -0.04, 0, HL, HR), "N": (4, -30, -2), "W": (-6, 4, 1)})
c.k(3.0, **seat(0.00, -0.02, 0.06, 0, (-0.78, -1.02, -0.92), (0.78, -1.08, -0.98)))
c.k(4.5, **{**seat(-0.12, -0.04, 0.08, 0, HL, HR), "N": (6, 32, 2), "W": (-6, -4, -1)})
c.k(6.0, **seat(0.00, 0.00, 0.00, 0, HL, HR))
c.osc("P", 0.015, 5, comp=1)
