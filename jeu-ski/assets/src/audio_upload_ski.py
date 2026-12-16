# Téléverse les OGG de ../audio vers le compte du créateur (Open Cloud Assets, clé injectée par le proxy). Écrit audio/ids.json.
import json, os, subprocess, time, sys
OWNER = "11905484366"; D = os.path.join(os.path.dirname(__file__), "..", "audio")
def curl(a): return subprocess.run(["curl", "-sS"] + a, capture_output=True, text=True).stdout
names = sorted(f[:-4] for f in os.listdir(D) if f.endswith(".ogg"))
ids_path = os.path.join(D, "ids.json"); res = json.load(open(ids_path)) if os.path.exists(ids_path) else {}
ops = {}
for n in names:
    if n in res and res[n].get("id"): continue
    req = json.dumps({"assetType": "Audio", "displayName": "ski_" + n, "description": f"ski_{n} son synthetique (Ski & Snow Battle)", "creationContext": {"creator": {"userId": OWNER}}})
    out = curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", f"request={req}", "-F", f"fileContent=@{D}/{n}.ogg;type=audio/ogg"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(0.8)
if len(sys.argv) > 1: ops["ui_click"] = sys.argv[1]
for _ in range(30):
    pend = [n for n in ops if n not in res and ops[n]]
    if not pend: break
    time.sleep(6)
    for n in pend:
        r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        if r.get("done"):
            resp = r.get("response", {}); res[n] = {"id": resp.get("assetId"), "mod": resp.get("moderationResult", {}).get("moderationState"), "err": r.get("error")}
json.dump(res, open(ids_path, "w"), indent=1)
from collections import Counter
print(Counter(v["mod"] for v in res.values()), "sur", len(names))
