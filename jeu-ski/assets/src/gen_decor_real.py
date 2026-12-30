# Compare chaque FBX téléversé au modèle RÉEL relevé sur un serveur Roblox (tools/reel/pieces.luau) et écrit Config/DecorSizes.luau (tailles Blender exactes)
# et tools/emu/data/decor_reel.luau (relevé brut du serveur, rejoué par l'émulateur).
# Usage : <python avec bpy> assets/src/gen_decor_real.py <relevé (sortie de roblox_reel.py)>
# Pour chaque modèle : échelle moteur (studs Roblox bruts par stud Blender), origine Blender dans le repère du pivot Roblox, résidu pièce par pièce.
import json, os, sys, re
A = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.argv, args = sys.argv[:1], sys.argv[1:]
import bpy, itertools
from mathutils import Vector
raw = open(args[0], encoding="utf8").read(); real = json.loads(raw[raw.index("\n[") + 1:])[0]
files = {}
for d in ("fbx", "fbx_v2", "fbx_v3", "fbx_v4", "fbx_v5", "fbx_v6", "fbx_equip"):
    p = os.path.join(A, d)
    if os.path.isdir(p):
        for f in os.listdir(p):
            if f.endswith(".fbx"): files[f[:-4]] = os.path.join(p, f)
AXES = {"x,z,-y": lambda v: (v[0], v[2], -v[1]), "-x,z,y": lambda v: (-v[0], v[2], v[1])}
out, worst = {}, []
for name in sorted(real):
    bits = real[name].split(";"); ext = [float(x) for x in bits[0].split(",")]
    rp = {}
    for b in bits[1:]:
        f = b.rsplit(",", 6); rp.setdefault(f[0], []).append([float(x) for x in f[1:]])
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=files[name])
    bp = {}
    for o in bpy.data.objects:
        if o.type != "MESH": continue
        vs = [o.matrix_world @ v.co for v in o.data.vertices]
        lo = [min(v[i] for v in vs) for i in range(3)]; hi = [max(v[i] for v in vs) for i in range(3)]
        bp.setdefault(re.sub(r"\.\d{3}$", "", o.name), []).append((lo, hi))
    alls = [b for l in bp.values() for b in l]
    lo = [min(b[0][i] for b in alls) for i in range(3)]; hi = [max(b[1][i] for b in alls) for i in range(3)]
    k = ext[1] / (hi[2] - lo[2]); res = {}
    base = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]
    if name.startswith("Equip_"): base = [0, 0, 0]  # équipement : l'origine est le point d'attache, pas le centre de la base ; le pivot importé la suit
    for ax, fn in AXES.items():
        e = 0; miss = 0
        for n, l in rp.items():
            if n not in bp or len(l) != len(bp[n]): miss += 1; continue
            if len(l) > 1: continue
            b = bp[n][0]; c = fn([(b[0][i] + b[1][i]) / 2 - base[i] for i in range(3)])
            e = max(e, *(abs(c[i] - l[0][i] / k) for i in range(3)))
        res[ax] = (e, miss)
    sz = (hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1])
    dev = max(abs(ext[i] / k - sz[i]) for i in range(3))
    o = {a: fn([-x for x in base]) for a, fn in AXES.items()}
    best = min(res, key=lambda a: res[a][0])
    print(f"{name:24} k={k:7.3f} taille={sz[0]:.2f}x{sz[1]:.2f}x{sz[2]:.2f} écart boîte={dev:.3f} résidus {res} axe={best} origine/pivot={tuple(round(x,3) for x in o[best])} pieces={len(alls)}/{len(bits)-1}")
    out[name] = {"k": k, "size": sz, "axis": best, "o": o[best], "res": res[best][0]}
J = os.path.dirname(A)
with open(os.path.join(J, "src/ReplicatedStorage/Config/DecorSizes.luau"), "w", encoding="utf8") as f:
    f.write("--!strict\n-- Config/DecorSizes : taille EXACTE (studs, X Y Z Roblox) de chaque modèle téléversé, mesurée dans son FBX. Généré par assets/src/gen_decor_real.py.\n"
            "-- L'import Open Cloud livre les modèles en centimètres (×100), réduits pour qu'aucune pièce ne dépasse 2048 studs : DecorLoader les ramène à cette taille.\nreturn {\n")
    for n in sorted(out): f.write("\t%s = { %.3f, %.3f, %.3f },\n" % (n, *out[n]["size"]))
    f.write("} :: { [string]: { number } }\n")
os.makedirs(os.path.join(J, "tools/emu/data"), exist_ok=True)
with open(os.path.join(J, "tools/emu/data/decor_reel.luau"), "w", encoding="utf8") as f:
    f.write("--!nocheck\n-- Relevé sur un vrai serveur Roblox (tools/reel/pieces.luau) : \"X,Y,Z;pièce,cx,cy,cz,sx,sy,sz;…\" en studs bruts, centre par rapport au pivot.\nreturn {\n")
    for n in sorted(real): f.write('\t%s = "%s",\n' % (n, real[n]))
    f.write("}\n")
bad = [n for n in out if out[n]["res"] > 0.2 or max(abs(x) for x in out[n]["o"]) > 0.2]
print("modèles :", len(out), "calage anormal :", bad); sys.exit(1 if bad else 0)
