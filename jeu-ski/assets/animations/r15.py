"""Rig R15 de Roblox : constantes, quaternions et cinématique directe (numpy pur, sans bpy).

SOURCE DES CONSTANTES (vérifiée par deux publications indépendantes, toutes deux identiques à 0,01 stud près) :
  * MaximumADHD/Roblox-Client-Tracker, avatar/unification/UnificationScaleOldRigMethod.lua, table `UnificationScale.Target`
    (tailles de pièces et C0/C1 de chaque Motor6D du R15 par défaut) ;
  * gist « R15 Rig » (malice-nz), dump d'un R15 réel : Neck C0 (0,0.8,0) C1 (0,-0.5,0), RightShoulder C0 (1,0.56,0) C1 (-0.5,0.39,0).
Toutes les rotations de C0 et C1 sont l'identité en R15 : seules les translations comptent.
Les C0 / C1 d'avatars réels varient (proportions, échelle) : le moteur de jeu met à l'échelle la translation de la racine
(voir AnimRunner : rapport de longueur de jambe).

Repère Roblox : +X droite du personnage, +Y haut, +Z arrière (il regarde vers -Z). Droitier.
Motor6D : Part1.CFrame = Part0.CFrame * C0 * Transform * C1:Inverse().
Euler Roblox : CFrame.Angles(rx, ry, rz) = Rx * Ry * Rz.
"""
from __future__ import annotations
import numpy as np

# ---- Articulations (ordre = ordre de FK : un parent avant ses enfants) ------------------------------------------------
JOINTS = ["R", "W", "N", "LS", "LE", "LW", "RS", "RE", "RW", "LH", "LK", "LA", "RH", "RK", "RA"]
JIDX = {j: i for i, j in enumerate(JOINTS)}
MOTOR_NAME = {
    "R": "Root", "W": "Waist", "N": "Neck",
    "LS": "LeftShoulder", "LE": "LeftElbow", "LW": "LeftWrist",
    "RS": "RightShoulder", "RE": "RightElbow", "RW": "RightWrist",
    "LH": "LeftHip", "LK": "LeftKnee", "LA": "LeftAnkle",
    "RH": "RightHip", "RK": "RightKnee", "RA": "RightAnkle",
}
MIRROR = {"R": "R", "W": "W", "N": "N", "LS": "RS", "RS": "LS", "LE": "RE", "RE": "LE", "LW": "RW", "RW": "LW",
          "LH": "RH", "RH": "LH", "LK": "RK", "RK": "LK", "LA": "RA", "RA": "LA"}

# Pièce enfant (Part1) de chaque articulation, et pièce parente (Part0).
PART1 = {"R": "LowerTorso", "W": "UpperTorso", "N": "Head",
         "LS": "LeftUpperArm", "LE": "LeftLowerArm", "LW": "LeftHand",
         "RS": "RightUpperArm", "RE": "RightLowerArm", "RW": "RightHand",
         "LH": "LeftUpperLeg", "LK": "LeftLowerLeg", "LA": "LeftFoot",
         "RH": "RightUpperLeg", "RK": "RightLowerLeg", "RA": "RightFoot"}
PARENT_JOINT = {"R": None, "W": "R", "N": "W", "LS": "W", "LE": "LS", "LW": "LE", "RS": "W", "RE": "RS", "RW": "RE",
                "LH": "R", "LK": "LH", "LA": "LK", "RH": "R", "RK": "RH", "RA": "RK"}

# Translations C0 (côté Part0) et C1 (côté Part1), studs.
C0 = {
    "R": (0, -1.0, 0), "W": (0, 0.200025, 0), "N": (0, 0.800017, 0),
    "LS": (-1.0, 0.563017, 0), "LE": (0, -0.334165, 0), "LW": (0, -0.500929, 0),
    "RS": (1.0, 0.563017, 0), "RE": (0, -0.334165, 0), "RW": (0, -0.500929, 0),
    "LH": (-0.5, -0.199972, 0), "LK": (0, -0.400946, 0), "LA": (0, -0.547157, 0),
    "RH": (0.5, -0.199972, 0), "RK": (0, -0.400946, 0), "RA": (0, -0.547157, 0),
}
C1 = {
    "R": (0, -0.199972, 0), "W": (0, -0.799986, 0), "N": (0, -0.5, 0),
    "LS": (0.5, 0.394327, 0), "LE": (0, 0.258579, 0), "LW": (0, 0.125045, 0),
    "RS": (-0.5, 0.394327, 0), "RE": (0, 0.258579, 0), "RW": (0, 0.125045, 0),
    "LH": (0, 0.420782, 0), "LK": (0, 0.379174, 0), "LA": (0, 0.101940, 0),
    "RH": (0, 0.420782, 0), "RK": (0, 0.379174, 0), "RA": (0, 0.101940, 0),
}
SIZES = {
    "HumanoidRootPart": (2, 2, 1), "LowerTorso": (2, 0.4, 1), "UpperTorso": (2, 1.6, 1), "Head": (1.2, 1.2, 1.2),
    "LeftUpperArm": (1, 1.1687, 1), "RightUpperArm": (1, 1.1687, 1), "LeftLowerArm": (1, 1.0519, 1), "RightLowerArm": (1, 1.0519, 1),
    "LeftHand": (1, 0.3, 1), "RightHand": (1, 0.3, 1),
    "LeftUpperLeg": (1, 1.2166, 1), "RightUpperLeg": (1, 1.2166, 1), "LeftLowerLeg": (1, 1.1931, 1), "RightLowerLeg": (1, 1.1931, 1),
    "LeftFoot": (1, 0.3, 1), "RightFoot": (1, 0.3, 1),
}
PARTS = list(SIZES.keys())
FOOT_HALF = 0.15          # demi-épaisseur du pied : la semelle est à 0,15 sous le centre du pied
ANKLE_ABOVE_SOLE = 0.15 + C1["LA"][1]  # cheville : 0,2519 au-dessus de la semelle
GROUND_Y = -3.0           # semelle au sol quand la pose est neutre, dans le repère de la HumanoidRootPart

# ---- Quaternions (x, y, z, w) -----------------------------------------------------------------------------------------
def qmul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return np.array([aw*bx + ax*bw + ay*bz - az*by,
                     aw*by - ax*bz + ay*bw + az*bx,
                     aw*bz + ax*by - ay*bx + az*bw,
                     aw*bw - ax*bx - ay*by - az*bz])

def qconj(q):
    return np.array([-q[0], -q[1], -q[2], q[3]])

def qnorm(q):
    n = np.linalg.norm(q)
    return q / n if n > 1e-12 else np.array([0, 0, 0, 1.0])

def qaxis(axis, ang):
    a = np.asarray(axis, float); a = a / np.linalg.norm(a)
    s = np.sin(ang / 2)
    return np.array([a[0]*s, a[1]*s, a[2]*s, np.cos(ang/2)])

def qeuler_xyz(rx, ry, rz):
    """CFrame.Angles(rx, ry, rz) = Rx * Ry * Rz (radians)."""
    return qmul(qmul(qaxis((1, 0, 0), rx), qaxis((0, 1, 0), ry)), qaxis((0, 0, 1), rz))

def q2m(q):
    x, y, z, w = qnorm(q)
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                     [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                     [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])

def m2q(m):
    t = m[0, 0] + m[1, 1] + m[2, 2]
    if t > 0:
        s = np.sqrt(t + 1) * 2
        q = [(m[2, 1]-m[1, 2])/s, (m[0, 2]-m[2, 0])/s, (m[1, 0]-m[0, 1])/s, s/4]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = np.sqrt(1 + m[0, 0] - m[1, 1] - m[2, 2]) * 2
        q = [s/4, (m[0, 1]+m[1, 0])/s, (m[0, 2]+m[2, 0])/s, (m[2, 1]-m[1, 2])/s]
    elif m[1, 1] > m[2, 2]:
        s = np.sqrt(1 + m[1, 1] - m[0, 0] - m[2, 2]) * 2
        q = [(m[0, 1]+m[1, 0])/s, s/4, (m[1, 2]+m[2, 1])/s, (m[0, 2]-m[2, 0])/s]
    else:
        s = np.sqrt(1 + m[2, 2] - m[0, 0] - m[1, 1]) * 2
        q = [(m[0, 2]+m[2, 0])/s, (m[1, 2]+m[2, 1])/s, s/4, (m[1, 0]-m[0, 1])/s]
    return qnorm(np.array(q))

def qrot(q, v):
    return q2m(q) @ np.asarray(v, float)

def qslerp(a, b, t):
    d = float(np.dot(a, b))
    if d < 0:
        b = -b; d = -d
    if d > 0.9995:
        return qnorm(a + (b - a) * t)
    th = np.arccos(min(1.0, d)); s = np.sin(th)
    return (a * np.sin((1 - t) * th) + b * np.sin(t * th)) / s

def qangle(a, b):
    d = abs(float(np.dot(qnorm(a), qnorm(b))))
    return 2 * np.arccos(min(1.0, d))

def qmirror(q):
    """Miroir gauche/droite (plan YZ du personnage : x -> -x) : pseudo-vecteur, on garde x et on inverse y, z."""
    return np.array([q[0], -q[1], -q[2], q[3]])

def mat4(R=None, p=None):
    m = np.eye(4)
    if R is not None: m[:3, :3] = R
    if p is not None: m[:3, 3] = p
    return m

def cf_translate(t):
    return mat4(None, t)

# ---- Cinématique directe ----------------------------------------------------------------------------------------------
def fk(quats: dict, root_pos=(0, 0, 0), hrp=None):
    """quats : {joint: quaternion (x,y,z,w)} (Transform de chaque Motor6D ; absent = identité),
    root_pos : translation du Transform de Root. hrp : matrice 4x4 de la HumanoidRootPart (identité par défaut).
    Retour : {pièce: matrice 4x4 monde}, y compris HumanoidRootPart. Formule Roblox exacte :
    Part1 = Part0 * C0 * Transform * C1^-1."""
    out = {"HumanoidRootPart": np.eye(4) if hrp is None else hrp}
    pj = {}  # pièce de chaque articulation
    for j in JOINTS:
        parent = PARENT_JOINT[j]
        p0 = out["HumanoidRootPart"] if parent is None else out[PART1[parent]]
        T = mat4(q2m(quats.get(j, np.array([0, 0, 0, 1.0]))), root_pos if j == "R" else None)
        c1inv = cf_translate(-np.asarray(C1[j], float))
        out[PART1[j]] = p0 @ cf_translate(C0[j]) @ T @ c1inv
    return out

def joint_frames(quats, root_pos=(0, 0, 0)):
    """Position monde du point d'articulation de chaque Motor6D (Part0 * C0 * Transform)."""
    parts = fk(quats, root_pos)
    res = {}
    for j in JOINTS:
        parent = PARENT_JOINT[j]
        p0 = parts["HumanoidRootPart"] if parent is None else parts[PART1[parent]]
        T = mat4(q2m(quats.get(j, np.array([0, 0, 0, 1.0]))), root_pos if j == "R" else None)
        res[j] = p0 @ cf_translate(C0[j]) @ T
    return res

def sole_position(parts, side):
    """Centre de la semelle du pied (monde)."""
    m = parts["LeftFoot" if side == "L" else "RightFoot"]
    return (m @ np.array([0, -FOOT_HALF, 0, 1.0]))[:3]

# Longueurs de chaîne (segments alignés sur -Y au repos), déduites des C0/C1
LEG_L1 = -C0["LK"][1] + C1["LH"][1]   # hanche -> genou
LEG_L2 = C1["LK"][1] - C0["LA"][1]    # genou -> cheville
ARM_L1 = -C0["LE"][1] + C1["LS"][1]   # épaule -> coude
ARM_L2 = C1["LE"][1] - C0["LW"][1]    # coude -> poignet
