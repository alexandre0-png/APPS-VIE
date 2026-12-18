"""Briques communes aux clips : appuis de pieds, mains, poses de base. Repère de la HumanoidRootPart : +X droite, +Y haut,
-Z avant ; sol à y = -3. Angles en degrés."""
import author as A

SX = 0.55  # demi-écartement des skis


def feet(zl=0.0, zr=0.0, yl=-3.0, yr=-3.0, x=SX, xl=None, xr=None, pitch=0.0, roll=0.0, yaw=0.0, pl=None, pr=None):
    """Appuis de pieds. roll > 0 : bord droit relevé (=> carre gauche) ; yaw < 0 sur le pied gauche = pointe vers l'intérieur."""
    return dict(LF=(-(x if xl is None else xl), yl, zl, pitch if pl is None else pl, yaw, roll),
                RF=((x if xr is None else xr), yr, zr, pitch if pr is None else pr, -yaw, roll))


def feet_rot(deg, x=SX, z=0.0, y=-3.0, roll=0.0, pitch=0.0, spread=0.0, dz_l=0.0, dz_r=0.0):
    """Appuis tournés d'un angle (yaw, degrés) autour du centre de la paire : planche (-80) ou skis de travers.
    spread : écartement supplémentaire le long de l'axe des pieds."""
    import math
    a = math.radians(deg)
    # pied gauche en (-x, 0), pied droit en (+x, 0), tournés d'un yaw `a` : (x', z') = (x cos a + z sin a, -x sin a + z cos a)
    def rot(px, pz):
        return (px * math.cos(a) + pz * math.sin(a), -px * math.sin(a) + pz * math.cos(a))
    lx, lz = rot(-(x + spread), 0); rx, rz = rot(x + spread, 0)
    return dict(LF=(lx, y, z + lz + dz_l, pitch, deg, roll), RF=(rx, y, z + rz + dz_r, pitch, deg, roll))


def hands(l=(-1.25, -0.35, -0.9), r=(1.25, -0.35, -0.9)):
    return dict(LHand=l, RHand=r)


def key_feet(c, t, **kw):
    return feet(**kw)
