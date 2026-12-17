# Lance un script v5 en N processus paralleles (rendus EEVEE lents en logiciel) puis fusionne les manifestes.
# Usage : python3 blender/v5_run.py <script.py> <dossier_sortie> <dossier_preview> <lot> [N=4] [id|prefixe* ...]
import os, sys, subprocess, json, glob
script, out, prev, lot = sys.argv[1:5]
n = int(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5].isdigit() else 4
ids = sys.argv[6:] if len(sys.argv) > 5 and sys.argv[5].isdigit() else sys.argv[5:]
py = "/tmp/bpyenv/bin/python"
procs = []
for i in range(n):
    env = dict(os.environ, SHARD="%d/%d" % (i, n))
    log = open(os.path.join(out, ".log_%s_%d.txt" % (lot, i)), "w") if os.path.isdir(out) else subprocess.DEVNULL
    procs.append(subprocess.Popen([py, script, out, "--preview", prev] + ids, env=env, stdout=log, stderr=subprocess.STDOUT))
codes = [p.wait() for p in procs]
mp = os.path.join(out, "manifest_%s.json" % lot)
man = json.load(open(mp)) if os.path.exists(mp) else {}
man.pop("kinds", None)
for f in glob.glob(os.path.join(out, ".shard_%s_*.json" % lot)):
    man.update(json.load(open(f))); os.remove(f)
man = dict(sorted(man.items()))
kinds = {v["kind"]: {"model": k, "target_h": v.get("target_h"), "biome": v.get("biome"), "height": v["height"]}
         for k, v in man.items() if k.startswith("decor_") and v.get("kind")}
if kinds: man["kinds"] = dict(sorted(kinds.items()))  # table des decors de course (Scenery.Kinds -> modele)
json.dump(man, open(mp, "w"), indent=1)
for f in glob.glob(os.path.join(out, ".log_%s_*.txt" % lot)):
    for line in open(f):
        if "parts=" in line or "Error" in line or "Traceback" in line or "rror:" in line: print(line.rstrip())
print("codes", codes, "manifest", len(man))
