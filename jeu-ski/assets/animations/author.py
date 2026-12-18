"""Authoring d'animations R15 : clés posées à la main (Python), IK de jambes/bras, courbes cubiques, échantillonnage à 30 Hz,
réduction de clés, export Luau + JSON.

Une clé = un temps + des CANAUX (tuples) :
  R  = (rx, ry, rz) degrés   rotation de la racine (Motor6D Root)        P = (x, y, z) studs  translation de la racine
  W, N, LS, LE, LW, RS, RE, RW, LH, LK, LA, RH, RK, RA = (rx, ry, rz) degrés   rotation FK d'une articulation
  LF, RF = (x, y, z, pitch, yaw, roll) : semelle du pied visée (studs/degrés, repère de la HumanoidRootPart, sol = y -3).
           Présent => IK de jambe (hanche, genou, cheville recalculés : le pied reste planté).
  LHand, RHand = (x, y, z) : poignet visé (IK de bras) ; présent => IK de bras.
Les canaux sont interpolés par courbes de Catmull-Rom (cubiques) entre leurs propres clés ; `stop=True` met la vitesse à
zéro sur la clé (arrêt net, anticipation) ; `ease` = "cr" (défaut), "lin" (linéaire), "hold" (marche).
Après évaluation : filtres de suivi (`follow`, `lag`, `osc`) pour le chevauchement et les oscillations.
Principes d'animation appliqués dans les clips : anticipation, accentuation (overshoot), chevauchement/suivi, arcs, poids.
"""
from __future__ import annotations
import json, math
import numpy as np
import r15
from r15 import JOINTS, JIDX

FPS = 30
ARM_MIN_REACH = 0.65
ARM_SOFT_REACH = 0.95
D2R = math.pi / 180
FK_JOINTS = ["W", "N", "LS", "LE", "LW", "RS", "RE", "RW", "LH", "LK", "LA", "RH", "RK", "RA"]
REST_FOOT = {"LF": (-0.5, r15.GROUND_Y, 0, 0, 0, 0), "RF": (0.5, r15.GROUND_Y, 0, 0, 0, 0)}
REST_WRIST = {"LHand": (-1.5, -0.7245, 0), "RHand": (1.5, -0.7245, 0)}
POLE_LEG = np.array([0.0, 0.0, -1.0])           # le genou pointe vers l'avant
POLE_ARM = {"L": np.array([-0.25, -0.35, 1.0]), "R": np.array([0.25, -0.35, 1.0])}  # le coude pointe vers l'arrière et l'extérieur

SIZES = {"R": 3, "P": 3, "LF": 6, "RF": 6, "LHand": 3, "RHand": 3}
for _j in FK_JOINTS:
    SIZES[_j] = 3


def _unit(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


class Clip:
    def __init__(self, name, dur, loop=False, partial=False, additive=False, usage="", props="ski"):
        self.props = props
        # La durée est ramenée à un nombre entier d'images (30 Hz) ; les temps des clés et événements suivent (même proportion).
        n_fr = max(1, math.ceil(float(dur) * FPS - 1e-6))
        self._ts = (n_fr / FPS) / float(dur)
        self.name, self.dur, self.loop = name, n_fr / FPS, loop
        self.partial, self.additive, self.usage = partial, additive, usage
        self.chan: dict[str, list] = {}
        self.events: list = []
        self.filters: list = []

    # -- saisie ---------------------------------------------------------------------------------------------------
    def k(self, t, ease="cr", stop=False, **chans):
        for name, val in chans.items():
            if name not in SIZES:
                raise KeyError(f"{self.name}: canal inconnu {name}")
            v = np.array(val, float)
            if v.size < SIZES[name]:  # complète avec le repos
                base = REST_FOOT.get(name) or REST_WRIST.get(name) or (0,) * SIZES[name]
                v = np.concatenate([v, np.array(base[v.size:], float)])
            self.chan.setdefault(name, []).append((float(t) * self._ts, v, ease, stop))
        return self

    def event(self, t, name):
        self.events.append((float(t) * self._ts, name))
        return self

    def osc(self, chan, amp, hz, phase=0.0, comp=0, env=None):
        """Oscillation sinusoïdale ajoutée à une composante (amp en degrés ou studs ; hz entier de la durée si boucle)."""
        self.filters.append(("osc", chan, amp, hz, phase, comp, env))
        return self

    def follow(self, dst, src, lag, gain, comp=0, srccomp=None):
        """Suivi/chevauchement : ajoute à dst le signal de src retardé (lissage du premier ordre, constante `lag` s)."""
        self.filters.append(("follow", dst, src, lag, gain, comp, comp if srccomp is None else srccomp))
        return self

    # -- évaluation ---------------------------------------------------------------------------------------------
    def _tangents(self, keys):
        n = len(keys); per = self.dur
        T = [k[0] for k in keys]; V = [k[1] for k in keys]
        tans = []
        for i in range(n):
            if keys[i][3]:
                tans.append(np.zeros_like(V[i])); continue
            if self.loop:
                tp, vp = (T[i - 1], V[i - 1]) if i > 0 else (T[-1] - per, V[-1])
                tn, vn = (T[i + 1], V[i + 1]) if i < n - 1 else (T[0] + per, V[0])
            else:
                if i == 0 or i == n - 1:
                    tans.append(np.zeros_like(V[i])); continue
                tp, vp, tn, vn = T[i - 1], V[i - 1], T[i + 1], V[i + 1]
            tans.append((vn - vp) / max(1e-9, tn - tp))
        return tans

    def _curve(self, keys, times):
        keys = sorted(keys, key=lambda k: k[0])
        n = len(keys); per = self.dur
        T = np.array([k[0] for k in keys]); V = np.array([k[1] for k in keys])
        tans = self._tangents(keys)
        out = np.zeros((len(times), V.shape[1]))
        for fi, t in enumerate(times):
            if self.loop:
                t = t % per
                idx = int(np.searchsorted(T, t, side="right")) - 1
                if idx < 0:   # avant la première clé : segment (dernière clé - période) -> première
                    t0, p0, m0, ez = T[-1] - per, V[-1], tans[-1], keys[-1][2]
                    t1, p1, m1 = T[0], V[0], tans[0]
                elif idx == n - 1:  # après la dernière clé : -> première + période
                    t0, p0, m0, ez = T[-1], V[-1], tans[-1], keys[-1][2]
                    t1, p1, m1 = T[0] + per, V[0], tans[0]
                else:
                    t0, p0, m0, ez = T[idx], V[idx], tans[idx], keys[idx][2]
                    t1, p1, m1 = T[idx + 1], V[idx + 1], tans[idx + 1]
            else:
                if t <= T[0]:
                    out[fi] = V[0]; continue
                if t >= T[-1]:
                    out[fi] = V[-1]; continue
                idx = int(np.searchsorted(T, t, side="right")) - 1
                t0, p0, m0, ez = T[idx], V[idx], tans[idx], keys[idx][2]
                t1, p1, m1 = T[idx + 1], V[idx + 1], tans[idx + 1]
            u = (t - t0) / (t1 - t0)
            if ez == "hold":
                out[fi] = p0; continue
            if ez == "lin":
                out[fi] = p0 + (p1 - p0) * u; continue
            h = t1 - t0
            u2, u3 = u * u, u * u * u
            out[fi] = (2*u3 - 3*u2 + 1) * p0 + (u3 - 2*u2 + u) * h * m0 + (-2*u3 + 3*u2) * p1 + (u3 - u2) * h * m1
        return out

    def channels(self, times):
        res = {}
        for name, keys in self.chan.items():
            if len(keys) == 1:
                res[name] = np.tile(keys[0][1], (len(times), 1))
            else:
                res[name] = self._curve(keys, times)
        return res

    def _apply_filters(self, ch, times):
        for f in self.filters:
            if f[0] == "osc":
                _, chan, amp, hz, phase, comp, env = f
                if chan not in ch:
                    ch[chan] = np.zeros((len(times), SIZES[chan]))
                e = np.ones(len(times)) if env is None else np.array([env(t) for t in times])
                ch[chan][:, comp] += amp * np.sin(2 * math.pi * (hz * np.asarray(times) / self.dur + phase)) * e
            elif f[0] == "follow":
                _, dst, src, lag, gain, comp, sc = f
                if dst not in ch:
                    ch[dst] = np.zeros((len(times), SIZES[dst]))
                sig = ch[src][:, sc]
                out = np.zeros_like(sig); a = 1 - math.exp(-(1 / FPS) / max(1e-4, lag))
                y = sig[0]
                for i, s in enumerate(sig):
                    y += (s - y) * a; out[i] = y
                ch[dst][:, comp] += gain * (out - sig)  # écart retardé : le « suivi »

    def reach_errors(self):
        """Erreur (studs) d'atteinte des cibles IK : pieds (semelle) et poignets, sur toutes les images."""
        N = int(round(self.dur * FPS))
        times = np.arange(0, N + 1) / FPS
        ch = self.channels(times); self._apply_filters(ch, times)
        worst = {"LF": 0.0, "RF": 0.0, "LHand": 0.0, "RHand": 0.0}
        for fi in range(len(times)):
            c = {k: v[fi] for k, v in ch.items()}
            qs, rp = solve_frame(c)
            Q = {j: qs[i] for i, j in enumerate(JOINTS)}
            parts = r15.fk(Q, rp); jf = r15.joint_frames(Q, rp)
            for side, f in (("L", "LF"), ("R", "RF")):
                if f in c:
                    worst[f] = max(worst[f], float(np.linalg.norm(r15.sole_position(parts, side) - c[f][:3])))
            for j, h in (("LW", "LHand"), ("RW", "RHand")):
                if h in c:
                    worst[h] = max(worst[h], float(np.linalg.norm(jf[j][:3, 3] - c[h])))
        return worst

    # -- résolution ---------------------------------------------------------------------------------------------
    def solve(self):
        """Retour : (frames N+1, quats[N+1][15][4], rootpos[N+1][3]). Pour une boucle, la dernière image == la première."""
        N = int(round(self.dur * FPS))
        if self.loop:
            times = (np.arange(-N, 2 * N + 1)) / FPS  # 3 périodes : les filtres de suivi sont périodiques
        else:
            times = np.arange(0, N + 1) / FPS
        ch = self.channels(times)
        self._apply_filters(ch, times)
        quats = np.zeros((len(times), 15, 4)); quats[:, :, 3] = 1
        rootp = np.zeros((len(times), 3))
        for fi in range(len(times)):
            quats[fi], rootp[fi] = solve_frame({k: v[fi] for k, v in ch.items()})
        if self.loop:
            quats = quats[N:2 * N + 1]; rootp = rootp[N:2 * N + 1]
        # limiteur de vitesse angulaire (IK : bascules de torsion) : au plus MAX_STEP degrés par image à 30 Hz (soit ~12° par 8 ms),
        # passes avant puis arrière pour ne pas déphaser le geste ; les boucles sont traitées sur 3 périodes avant d'être recoupées.
        quats = _rate_limit(quats, MAX_STEP * D2R)
        # continuité de signe
        for j in range(15):
            for fi in range(1, len(quats)):
                if np.dot(quats[fi, j], quats[fi - 1, j]) < 0:
                    quats[fi, j] *= -1
        return N + 1, quats, rootp


MAX_STEP = 45.0


def _rate_limit(q, max_ang):
    out = q.copy()
    n = len(out)
    for order in (range(1, n), range(n - 2, -1, -1)):
        prev = None
        for i in order:
            j0 = i - 1 if order.start < order.stop else i + 1
            for j in range(15):
                a, b = out[j0, j], out[i, j]
                if np.dot(a, b) < 0:
                    b = -b
                ang = r15.qangle(a, b)
                if ang > max_ang:
                    out[i, j] = r15.qslerp(a, b, max_ang / ang)
                else:
                    out[i, j] = b
    return out


def _eq(v):
    return r15.qeuler_xyz(v[0] * D2R, v[1] * D2R, v[2] * D2R)


def _rot_between(a, b):
    a = _unit(a); b = _unit(b)
    c = float(np.dot(a, b))
    if c > 0.999999:
        return np.eye(3)
    if c < -0.999999:
        ax = _unit(np.cross(a, [1.0, 0, 0]) if abs(a[0]) < 0.9 else np.cross(a, [0, 1.0, 0]))
        return r15.q2m(r15.qaxis(ax, math.pi))
    ax = np.cross(a, b)
    return r15.q2m(r15.qaxis(ax, math.acos(c)))


def ik_two_bone(origin, target, v1, v2, theta_sign, pole, carry=False):
    """IK à deux segments (hanche-genou-cheville, épaule-coude-poignet) exacte pour les C0/C1 réels de R15.
    v1 : vecteur (repère local du segment haut) de l'articulation haute à l'articulation médiane ; v2 : médiane -> extrémité
    (le segment bas pend le long de -Y et ne tourne qu'autour de X). theta_sign : -1 genou (le mollet part vers l'arrière),
    +1 coude (l'avant-bras part vers l'avant). pole : direction monde vers laquelle pointe la bosse de l'articulation.
    Retour (R monde du segment haut, angle θ du Motor6D médian, extrémité atteinte)."""
    v1 = np.asarray(v1, float); l1sq = float(v1 @ v1); l2 = abs(v2[1]); a = -v1[1]
    d = np.asarray(target, float) - origin
    D2 = float(d @ d)
    lo, hi = l1sq + l2 * l2 - 2 * l2 * a + 1e-5, l1sq + l2 * l2 + 2 * l2 * a - 1e-5
    D2 = min(max(D2, lo), hi)
    cphi = (D2 - l1sq - l2 * l2) / (2 * l2 * a)
    phi = math.acos(max(-1.0, min(1.0, cphi)))
    theta = theta_sign * phi
    wl = v1 + l2 * np.array([0.0, -math.cos(theta), -math.sin(theta)])
    dh = _unit(d) if np.linalg.norm(d) > 1e-9 else np.array([0, -1.0, 0])
    Ra = _rot_between(wl, dh)
    e0 = Ra @ v1
    ep = e0 - float(e0 @ dh) * dh
    pole = np.asarray(pole, float)
    if carry:  # le pôle (genou) suit la rotation du membre depuis la position pendante : stable pour une jambe levée vers l'avant
        pole = _rot_between(np.array([0.0, -1.0, 0.0]), dh) @ pole
    pp = pole - float(pole @ dh) * dh
    # pôle quasi parallèle à l'axe du membre (bras tendu vers l'arrière en snowboard...) : torsion instable. On mélange
    # progressivement avec un pôle secondaire (coude vers le bas) pour garder une torsion continue.
    ratio = float(np.linalg.norm(pp) / max(1e-9, np.linalg.norm(pole)))
    if ratio < 0.55:
        alt = np.array([0.3 * (1 if pole[0] >= 0 else -1), -1.0, 0.0])
        alt_p = alt - float(alt @ dh) * dh
        if np.linalg.norm(alt_p) > 1e-6:
            k = (0.55 - ratio) / 0.55 * 3.0
            pp = pp + _unit(alt_p) * k * max(np.linalg.norm(pp), 0.2)
    psi = 0.0
    if np.linalg.norm(ep) > 1e-6 and np.linalg.norm(pp) > 1e-6:
        ep, pp = _unit(ep), _unit(pp)
        psi = math.atan2(float(np.dot(np.cross(ep, pp), dh)), float(ep @ pp))
    Rs = r15.q2m(r15.qaxis(dh, psi)) @ Ra
    return Rs, theta, origin + dh * math.sqrt(D2)


def solve_frame(c):
    """Canaux évalués d'UNE image -> (quats[15][4], rootpos[3])."""
    quats = np.zeros((15, 4)); quats[:, 3] = 1
    zero3 = np.zeros(3)
    quats[JIDX["R"]] = _eq(c.get("R", zero3))
    rootp = np.array(c.get("P", zero3), float)
    for j in FK_JOINTS:
        if j in c:
            quats[JIDX[j]] = _eq(c[j])
    # repères pour l'IK
    parts = r15.fk({j: quats[JIDX[j]] for j in JOINTS}, rootp)
    for side, hip, knee, ank, fname in (("L", "LH", "LK", "LA", "LF"), ("R", "RH", "RK", "RA", "RF")):
        if fname not in c:
            continue
        f = c[fname]
        # orientation du pied : cap (yaw) puis bascule pointe/talon (pitch, axe latéral du pied) puis carre (roll, axe avant)
        Rf = r15.q2m(r15.qaxis((0, 1, 0), f[4] * D2R)) @ r15.q2m(r15.qaxis((1, 0, 0), f[3] * D2R)) @ r15.q2m(r15.qaxis((0, 0, 1), f[5] * D2R))
        sole = np.array(f[:3], float)
        centre = sole + Rf @ np.array([0, r15.FOOT_HALF, 0])
        ankle = centre + Rf @ np.array([0, r15.C1["LA"][1], 0])
        lt = parts["LowerTorso"]
        hip_pos = (lt @ r15.cf_translate(r15.C0[hip]))[:3, 3]
        v1 = np.array(r15.C0[knee]) - np.array(r15.C1[hip]); v2 = np.array(r15.C0[ank]) - np.array(r15.C1[knee])
        Rh, theta, _ = ik_two_bone(hip_pos, ankle, v1, v2, -1.0, Rf @ POLE_LEG, carry=True)  # genou dans l'axe du pied
        qh = r15.m2q(lt[:3, :3].T @ Rh)
        Rk = r15.q2m(r15.qaxis((1, 0, 0), theta))
        qa = r15.m2q((Rh @ Rk).T @ Rf)
        quats[JIDX[hip]] = qh
        quats[JIDX[knee]] = r15.qaxis((1, 0, 0), theta)
        quats[JIDX[ank]] = qa
    parts = r15.fk({j: quats[JIDX[j]] for j in JOINTS}, rootp)
    for side, sh, el, wr, hname in (("L", "LS", "LE", "LW", "LHand"), ("R", "RS", "RE", "RW", "RHand")):
        if hname not in c:
            continue
        ut = parts["UpperTorso"]
        sh_pos = (ut @ r15.cf_translate(r15.C0[sh]))[:3, 3]
        wrist = np.array(c[hname], float)
        # distance minimale épaule-poignet : plus près, le coude est plié à fond et la direction du bras devient instable
        # (sauts de 40° en 1/120 s quand la main croise l'épaule). 0,65 stud = coude à ~100°.
        dd = wrist - sh_pos
        nd = float(np.linalg.norm(dd))
        if nd < ARM_SOFT_REACH:
            # poussée latérale continue : la main qui croise l'épaule passe À CÔTÉ (côté extérieur), sans bascule de direction
            dd = dd + np.array([(-1.0 if side == "L" else 1.0) * (ARM_SOFT_REACH - nd) * 1.2, 0.0, 0.0])
            nd = float(np.linalg.norm(dd))
            if nd < ARM_MIN_REACH:
                dd = dd / max(nd, 1e-6) * ARM_MIN_REACH
            wrist = sh_pos + dd
        v1 = np.array(r15.C0[el]) - np.array(r15.C1[sh]); v2 = np.array(r15.C0[wr]) - np.array(r15.C1[el])
        Rs, theta, _ = ik_two_bone(sh_pos, wrist, v1, v2, 1.0, ut[:3, :3] @ POLE_ARM[side])  # coude dans le repère du buste
        quats[JIDX[sh]] = r15.m2q(ut[:3, :3].T @ Rs)
        quats[JIDX[el]] = r15.qaxis((1, 0, 0), theta)
    return quats, rootp


class AdditiveClip(Clip):
    """Clip additif calculé comme delta d'un clip cible par rapport à un clip de base (mêmes durée et boucle) :
    D = Qcible * Qbase^-1 (Transform' = D * Transform), delta de translation de racine."""
    def __init__(self, name, target, base, usage=""):
        assert abs(target.dur - base.dur) < 1e-6 and target.loop == base.loop
        super().__init__(name, target.dur, loop=target.loop, partial=False, additive=True, usage=usage, props=target.props)
        self.target, self.base = target, base

    def solve(self):
        n, qt, pt = self.target.solve()
        _, qb, pb = self.base.solve()
        q = np.zeros_like(qt); p = pt - pb
        for fi in range(n):
            for j in range(15):
                q[fi, j] = r15.qnorm(r15.qmul(qt[fi, j], r15.qconj(qb[fi, j])))
                if q[fi, j, 3] < 0:
                    q[fi, j] *= -1
        return n, q, p


# ---- Réduction de clés et export ---------------------------------------------------------------------------------------
def reduce_track(frames, values, tol, is_quat):
    """Douglas-Peucker : garde le minimum de clés pour que l'interpolation (slerp / linéaire) reste sous `tol`."""
    n = len(frames)
    keep = {0, n - 1}
    def err(i, a, b):
        t = (frames[i] - frames[a]) / (frames[b] - frames[a])
        if is_quat:
            return r15.qangle(r15.qslerp(values[a], values[b], t), values[i])
        return float(np.linalg.norm(values[a] + (values[b] - values[a]) * t - values[i]))
    stack = [(0, n - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        worst, wi = -1, -1
        for i in range(a + 1, b):
            e = err(i, a, b)
            if e > worst:
                worst, wi = e, i
        if worst > tol:
            keep.add(wi)
            stack.append((a, wi)); stack.append((wi, b))
    return sorted(keep)


QTOL = 0.08 * D2R   # 0,08 degré (0,3 : 0,023 stud d'erreur au pire ; < 0,01 stud visé)
PTOL = 0.002        # 2 mm


def build(clip: Clip):
    n, quats, rootp = clip.solve()
    frames = list(range(n))
    tracks = {}
    for j, name in enumerate(JOINTS):
        q = quats[:, j]
        ident = max(r15.qangle(q[i], np.array([0, 0, 0, 1.0])) for i in range(n))
        if ident < 0.05 * D2R and not (clip.partial and False):
            continue
        keep = reduce_track(frames, q, QTOL, True)
        tracks[name] = ([frames[i] for i in keep], [r15.qnorm(q[i]) for i in keep])
    root = None
    if np.max(np.abs(rootp)) > 1e-4:
        keep = reduce_track(frames, rootp, PTOL, False)
        root = ([frames[i] for i in keep], [rootp[i] for i in keep])
    return {"name": clip.name, "dur": clip.dur, "loop": clip.loop, "partial": clip.partial, "additive": clip.additive,
            "usage": clip.usage, "events": sorted(clip.events), "tracks": tracks, "root": root, "frames": n}


def _fmt(x, nd):
    s = f"{x:.{nd}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def to_luau(d):
    out = ["--!strict", "-- GENERE par assets/animations/build.py : ne pas modifier a la main (voir docs/ANIMATIONS.md).", "return {"]
    out.append(f'\tname = "{d["name"]}",')
    out.append(f'\tdur = {_fmt(d["dur"], 3)},')
    out.append(f'\tloop = {"true" if d["loop"] else "false"},')
    out.append(f'\tpartial = {"true" if d["partial"] else "false"},')
    out.append(f'\tadditive = {"true" if d["additive"] else "false"},')
    ev = ", ".join(f'{{ t = {_fmt(t, 3)}, n = "{n}" }}' for t, n in d["events"])
    out.append(f"\tevents = {{ {ev} }},")
    out.append("\ttracks = {")
    for name, (fr, qs) in d["tracks"].items():
        fl = ", ".join(str(f) for f in fr)
        ql = ", ".join(_fmt(c, 4) for q in qs for c in (q[0], q[1], q[2], q[3]))
        out.append(f"\t\t{name} = {{ f = {{ {fl} }}, q = {{ {ql} }} }},")
    out.append("\t},")
    if d["root"]:
        fr, ps = d["root"]
        fl = ", ".join(str(f) for f in fr)
        pl = ", ".join(_fmt(c, 3) for p in ps for c in p)
        out.append(f"\troot = {{ f = {{ {fl} }}, p = {{ {pl} }} }},")
    out.append("}")
    return "\n".join(out) + "\n"


def to_json(d):
    return {"name": d["name"], "dur": d["dur"], "loop": d["loop"], "partial": d["partial"], "additive": d["additive"],
            "frames": d["frames"],
            "tracks": {k: {"f": f, "q": [[round(float(c), 4) for c in q] for q in qs]} for k, (f, qs) in d["tracks"].items()},
            "root": None if not d["root"] else {"f": d["root"][0], "p": [[round(float(c), 3) for c in p] for p in d["root"][1]]}}
