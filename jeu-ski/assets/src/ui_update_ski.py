# Met à jour EN PLACE (nouvelle révision, mêmes ids) les images du kit à partir d'un dossier de rendus. Usage : python3 ui_update_ski.py <dossier_rendus>
import json, os, subprocess, sys, time
SRC = sys.argv[1]; D = os.path.join(os.path.dirname(__file__), "..", "ui"); ids = json.load(open(os.path.join(D, "ids.json")))
def curl(a): return subprocess.run(["curl", "-sS"] + a, capture_output=True, text=True).stdout
ops = {}
for f in sorted(os.listdir(SRC)):
    if not f.endswith(".png"): continue
    n = f[:-4]
    if n not in ids: print("ignoré (pas d'id)", n); continue
    req = json.dumps({"assetId": str(ids[n]["id"])})
    out = curl(["-X", "PATCH", f"https://apis.roblox.com/assets/v1/assets/{ids[n]['id']}", "--form-string", f"request={req}", "-F", f"fileContent=@{SRC}/{f};type=image/png"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(0.8)
done = {}
for _ in range(40):
    pend = [n for n in ops if n not in done and ops[n]]
    if not pend: break
    time.sleep(6)
    for n in pend:
        r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        if r.get("done"): done[n] = (r.get("response", {}).get("moderationResult", {}).get("moderationState"), r.get("error"))
from collections import Counter
print(Counter(v[0] for v in done.values()), "sur", len(ops), [(k, v[1]) for k, v in done.items() if v[1]][:3])
