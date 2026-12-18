"""Pipeline d'animation : clips (Python) -> Luau + JSON, vérifications Blender, planches de poses.
Usage (venv) : .venv/bin/python build.py [--only nom,nom] [--render] [--verify] [--no-export]
"""
import argparse, json, os, sys, subprocess
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import author as A, r15
import clips as C

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "../../src/ReplicatedStorage/Config/AnimClips"))
EXPORT = os.path.join(HERE, "export")
PREVIEW = os.path.join(HERE, "apercu")


def export(clips):
    os.makedirs(OUT, exist_ok=True); os.makedirs(EXPORT, exist_ok=True)
    keep = set()
    meta = []
    for c in clips:
        d = A.build(c)
        open(os.path.join(OUT, c.name + ".luau"), "w").write(A.to_luau(d))
        json.dump(A.to_json(d), open(os.path.join(EXPORT, c.name + ".json"), "w"))
        keep.add(c.name + ".luau")
        nk = sum(len(v[0]) for v in d["tracks"].values()) + (len(d["root"][0]) if d["root"] else 0)
        meta.append((c, d, nk))
    for f in os.listdir(OUT):
        if f.endswith(".luau") and f != "init.luau" and f not in keep:
            os.remove(os.path.join(OUT, f))
    lines = ["--!strict", "-- GENERE par assets/animations/build.py : ne pas modifier a la main (docs/ANIMATIONS.md).",
             "-- Index des clips : metadonnees immediates, donnees chargees a la demande (require du module enfant).",
             "local Clips = {}", "", "Clips.meta = {"]
    for c, d, nk in meta:
        ev = ", ".join(f'"{n}"' for _, n in d["events"])
        lines.append(f'\t{c.name} = {{ dur = {A._fmt(c.dur,3)}, loop = {"true" if c.loop else "false"}, partial = {"true" if c.partial else "false"}, additive = {"true" if c.additive else "false"}, keys = {nk}, usage = "{c.usage}" }},')
    lines += ["}", "", "Clips.names = {"] + [f'\t"{c.name}",' for c in clips] + ["}", "",
              "local registered: { [string]: any } = {}", "",
              "-- Enregistre des donnees (tests, surcharges) sans passer par les modules enfants.",
              "function Clips.register(name: string, data: any)", "\tregistered[name] = data", "end", "",
              "-- Donnees brutes d'un clip (nil si inconnu).",
              "function Clips.raw(name: string): any?",
              "\tif registered[name] then", "\t\treturn registered[name]", "\tend",
              "\tif Clips.meta[name] == nil then", "\t\treturn nil", "\tend",
              "\tlocal child = (script :: any):FindFirstChild(name)",
              "\tif child == nil then", "\t\treturn nil", "\tend",
              "\tlocal data = require(child :: ModuleScript)", "\tregistered[name] = data", "\treturn data", "end", "", "return Clips", ""]
    open(os.path.join(OUT, "init.luau"), "w").write("\n".join(lines))
    subprocess.run(["stylua", OUT], check=False, env={**os.environ, "PATH": os.path.expanduser("~/.roblox-tools/bin") + ":" + os.environ["PATH"]})
    return meta


def verify(clips, tol=0.01):
    """Données exportées -> pose reconstruite comme le jeu l'applique (interpolation des clés) -> comparée à
    (a) la FK Roblox sur la pose résolue, (b) l'armature Blender. Erreur max sur les centres et rotations de pièces (studs)."""
    import blender_rig as B
    rigs = {}
    report = []
    for c in clips:
        d = A.build(c)
        nfr, q, p = c.solve()
        if "v" not in rigs:
            rigs["v"] = B.Rig("none")
        rig = rigs["v"]
        worst_fk = worst_bl = 0.0
        for fi in range(0, nfr, 2):
            Qs = {}
            for j, name in enumerate(r15.JOINTS):
                tr = d["tracks"].get(name)
                Qs[name] = np.array([0, 0, 0, 1.0]) if tr is None else interp(tr, fi)
            pr = interp_p(d["root"], fi)
            exact = r15.fk({n: q[fi][i] for i, n in enumerate(r15.JOINTS)}, p[fi])
            rebuilt = r15.fk(Qs, pr)
            rig.set_pose(np.array([Qs[n] for n in r15.JOINTS]), pr)
            bw = rig.part_world()
            for pn, m in exact.items():
                if pn == "HumanoidRootPart":
                    continue
                worst_fk = max(worst_fk, np.linalg.norm(rebuilt[pn][:3, 3] - m[:3, 3]))
                # points aux 4 coins de la pièce (rotation + position)
                s = np.array(r15.SIZES[pn]) / 2
                for corner in ((s[0], s[1], s[2]), (-s[0], -s[1], s[2]), (s[0], -s[1], -s[2])):
                    a = (rebuilt[pn] @ np.append(corner, 1))[:3]
                    b = (exact[pn] @ np.append(corner, 1))[:3]
                    worst_fk = max(worst_fk, np.linalg.norm(a - b))
                mb = np.array(B.m_to_b(rebuilt[pn]))
                worst_bl = max(worst_bl, np.linalg.norm(mb[:3, 3] - bw[pn][:3, 3]), np.abs(mb[:3, :3] - bw[pn][:3, :3]).max() * 0.5)
        report.append((c.name, worst_fk, worst_bl))
    return report


GOLDEN = ["ski_tuck", "jump_land", "foot_run", "emote_dance", "snow_throw"]


def golden(clips):
    """Données d'or du test de non-régression (tests/animkit.luau) : positions/rotations de pièces reconstruites par la FK Python
    à partir des données EXPORTÉES (réinterpolées comme le moteur Luau). Régénérer après toute modification des clips."""
    out = ["--!strict", "-- GENERE par assets/animations/build.py --golden : ne pas modifier. Positions de pièces (repère HRP, studs)", "-- reconstruites à partir des données exportées. Test : tests/animkit.luau.", "return {"]
    parts = ["UpperTorso", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]
    for c in clips:
        if c.name not in GOLDEN:
            continue
        d = A.build(c)
        nfr, _, _ = c.solve()
        out.append(f'\t{c.name} = {{')
        for fi in sorted({0, nfr // 4, nfr // 2, (3 * nfr) // 4}):
            Qs = {n: (np.array([0, 0, 0, 1.0]) if d["tracks"].get(n) is None else interp(d["tracks"][n], fi)) for n in r15.JOINTS}
            fk = r15.fk(Qs, interp_p(d["root"], fi))
            row = ", ".join(f'{pn} = {{ p = {{ {", ".join("%.4f" % x for x in fk[pn][:3, 3])} }}, r = {{ {", ".join("%.4f" % x for x in fk[pn][:3, :3].flatten())} }} }}' for pn in parts)
            out.append(f'\t\t{{ frame = {fi}, {row} }},')
        out.append("\t},")
    out.append("}")
    p = os.path.normpath(os.path.join(HERE, "../../tests/data/anim_golden.luau"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write("\n".join(out) + "\n")
    subprocess.run(["stylua", p], check=False)
    return p


def interp(tr, frame):
    f, qs = tr
    if frame <= f[0]:
        return qs[0]
    if frame >= f[-1]:
        return qs[-1]
    i = int(np.searchsorted(f, frame, side="right")) - 1
    u = (frame - f[i]) / (f[i + 1] - f[i])
    a = np.array([round(float(x), 4) for x in qs[i]]); b = np.array([round(float(x), 4) for x in qs[i + 1]])
    return r15.qslerp(a, b, u)


def interp_p(root, frame):
    if not root:
        return np.zeros(3)
    f, ps = root
    if frame <= f[0]:
        return np.round(ps[0], 3)
    if frame >= f[-1]:
        return np.round(ps[-1], 3)
    i = int(np.searchsorted(f, frame, side="right")) - 1
    u = (frame - f[i]) / (f[i + 1] - f[i])
    return np.round(ps[i], 3) + (np.round(ps[i + 1], 3) - np.round(ps[i], 3)) * u


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--only"); ap.add_argument("--render", action="store_true"); ap.add_argument("--verify", action="store_true")
    ap.add_argument("--no-export", action="store_true"); ap.add_argument("--golden", action="store_true"); ap.add_argument("--contact", action="store_true"); ap.add_argument("--views", default="side,front")
    ap.add_argument("--n", type=int, default=8)
    a = ap.parse_args()
    clips = C.collect()
    sel = [c for c in clips if not a.only or c.name in a.only.split(",")]
    if not a.no_export:
        meta = export(clips)
        tot = sum(nk for _, _, nk in meta)
        print(f"{len(clips)} clips exportés, {tot} clés au total")
    if a.golden:
        print("golden :", golden(clips))
    if a.verify:
        rep = verify(sel)
        for n, f, b in rep:
            print(f"  {n:24s} export->FK {f:7.4f} stud   Blender {b:7.4f} stud")
        print("PIRE export->FK %.4f stud ; Blender %.4f stud" % (max(r[1] for r in rep), max(r[2] for r in rep)))
    if a.contact:
        import sheets, tempfile, shutil
        fam = {}
        for c in sel:
            fam.setdefault(C.family_of(c.name), []).append(c)
        tmp = tempfile.mkdtemp(prefix="anim_sheets_")
        os.makedirs(PREVIEW, exist_ok=True)
        for f in os.listdir(PREVIEW):
            if f.endswith(".png"):
                os.remove(os.path.join(PREVIEW, f))
        sheets.render_clips(sel, tmp, n=6, views=("side",), cell=(120, 160))
        from PIL import Image
        for name, cs in fam.items():
            out = os.path.join(PREVIEW, f"planche_{name}.png")
            sheets.combine([os.path.join(tmp, c.name + ".png") for c in cs], out, maxw=720)
            Image.open(out).convert("P", palette=Image.ADAPTIVE, colors=48).save(out, optimize=True)
        shutil.rmtree(tmp)
        print("planches par famille :", PREVIEW)
    if a.render:
        import sheets
        sheets.render_clips(sel, PREVIEW, n=a.n, views=tuple(a.views.split(",")))
        print("planches :", PREVIEW)
