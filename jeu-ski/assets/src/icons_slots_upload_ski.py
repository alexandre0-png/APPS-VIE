# Téléverse ui/*.png comme Images (Open Cloud). Écrit ui/ids.json {nom: {id, mod, err}}. Relançable (saute les déjà faits).
import json, os, subprocess, time, sys
OWNER = "11905484366"; D = os.path.join(os.path.dirname(__file__), "..", "icons_slots")
def curl(a): return subprocess.run(["curl", "-sS"] + a, capture_output=True, text=True).stdout
names = sorted(f[:-4] for f in os.listdir(D) if f.endswith(".png") and f.startswith("slot_"))
ids_path = os.path.join(D, "ids.json"); res = json.load(open(ids_path)) if os.path.exists(ids_path) else {}
ops = {}
if len(sys.argv) > 2: ops[sys.argv[1]] = sys.argv[2]
for n in names:
    if (n in res and res[n].get("id")) or n in ops: continue
    req = json.dumps({"assetType": "Image", "displayName": "ski_slot_" + n, "description": f"ski_slot_{n} (icône d emplacement)", "creationContext": {"creator": {"userId": OWNER}}})
    out = curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", f"request={req}", "-F", f"fileContent=@{D}/{n}.png;type=image/png"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(0.8)
for _ in range(40):
    pend = [n for n in ops if n not in res and ops[n]]
    if not pend: break
    time.sleep(6)
    for n in pend:
        r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        if r.get("done"):
            resp = r.get("response", {}); res[n] = {"id": resp.get("assetId"), "mod": resp.get("moderationResult", {}).get("moderationState"), "err": r.get("error")}
json.dump(res, open(ids_path, "w"), indent=1)
from collections import Counter
print(Counter((v["mod"], bool(v["id"])) for v in res.values()), "sur", len(names))
