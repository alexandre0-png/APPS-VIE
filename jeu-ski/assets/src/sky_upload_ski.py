# Téléverse sky/<ambiance>_<Face>.jpg comme Images (Open Cloud). Écrit sky/ids.json {nom: {id, mod, err}}. Relançable (saute les déjà faits).
# La clé est injectée par le proxy pour apis.roblox.com : l'en-tête x-api-key ci-dessous est factice.
import json, os, subprocess, time, sys
OWNER = "11905484366"; D = os.path.join(os.path.dirname(__file__), "..", "sky")
AMB = ["day", "high_altitude", "sunset", "night", "fog", "snowfall"]; FACES = ["Bk", "Dn", "Ft", "Lf", "Rt", "Up"]
def curl(a): return subprocess.run(["curl", "-sS", "-H", "x-api-key: proxy"] + a, capture_output=True, text=True).stdout
names = [f"{a}_{f}" for a in AMB for f in FACES if os.path.exists(os.path.join(D, f"{a}_{f}.jpg"))]
ids_path = os.path.join(D, "ids.json"); res = json.load(open(ids_path)) if os.path.exists(ids_path) else {}
ops = {}
if len(sys.argv) > 2: ops[sys.argv[1]] = sys.argv[2]
for n in names:
    if (n in res and res[n].get("id")) or n in ops: continue
    res.pop(n, None)
    req = json.dumps({"assetType": "Image", "displayName": "ski_sky_" + n, "description": f"ski_sky_{n} (ciel alpin, face de skybox)", "creationContext": {"creator": {"userId": OWNER}}})
    out = curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", f"request={req}", "-F", f"fileContent=@{D}/{n}.jpg;type=image/jpeg"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(0.8)
for _ in range(40):
    pend = [n for n in ops if n not in res and ops[n]]
    if not pend: break
    time.sleep(6)
    for n in pend:
        try: r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        except Exception: continue
        if r.get("done"):
            resp = r.get("response", {}); res[n] = {"id": resp.get("assetId"), "mod": resp.get("moderationResult", {}).get("moderationState"), "err": r.get("error")}
    json.dump(res, open(ids_path, "w"), indent=1)
json.dump(res, open(ids_path, "w"), indent=1)
from collections import Counter
print(Counter((v["mod"], bool(v["id"])) for v in res.values()), "sur", len(names))
