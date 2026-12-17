# Televerse les icones PNG de art/out/icones/ (lot art4) via l'Assets API Roblox Open Cloud ; ecrit art/out/icones/ids_icones.json.
# Calque sur upload_islands.py : l'authentification est injectee par le proxy de l'environnement (aucune cle ici), reprise sur 429.
# Type d'asset : "Image" par defaut (la doc Open Cloud indique qu'un id de Decal ne se charge pas quand un script l'affecte
# a ImageLabel.Image ; un upload Image donne directement l'id utilisable en rbxassetid://). ICON_ASSET_TYPE=Decal pour forcer.
# Un PNG deja televerse avec le meme contenu (sha256) n'est pas renvoye.
# Usage : python3 tools/blender/upload_icones.py [nom ...]
# Lot pictos : ICON_LOT=pictos python3 tools/blender/upload_icones.py  (dossier art/out/pictos/, ids_pictos.json,
# planches exclues ; displayName wildrush_<nom> identique).
import json, os, subprocess, sys, time, hashlib

LOT = os.environ.get("ICON_LOT", "icones")
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out", LOT)
OUTJ = os.path.join(ROOT, "ids_%s.json" % LOT)
OWNER = "11905484366"
ATYPE = os.environ.get("ICON_ASSET_TYPE", "Image")


def curl(args):
    return subprocess.run(["curl", "-sS", "-w", "\n%{http_code}"] + args, capture_output=True, text=True).stdout


def call(args):
    body = ""
    for i in range(8):
        out = curl(args)
        body, _, code = out.rpartition("\n")
        if code == "429":
            time.sleep(10 * (i + 1))
            continue
        return body
    return body


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


names = sys.argv[1:] or sorted(f[:-4] for f in os.listdir(ROOT) if f.endswith(".png") and "planche" not in f)
res = json.load(open(OUTJ)) if os.path.exists(OUTJ) else {}
ops = {}
for n in names:
    p = os.path.join(ROOT, n + ".png")
    h = sha(p)
    old = res.get(n)
    if old and old.get("sha256") == h and old.get("moderation") in ("Approved", "Reviewing"):
        continue
    req = json.dumps({"assetType": ATYPE, "displayName": "wildrush_" + n, "description": "Wild Rush icone interface " + n,
                      "creationContext": {"creator": {"userId": OWNER}}})
    body = call(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", "request=" + req,
                 "-F", "fileContent=@%s;type=image/png" % p])
    try:
        ops[n] = (json.loads(body)["operationId"], h)
    except Exception:
        print("ECHEC envoi", n, body[:300])
    time.sleep(1.5)
done = set()
for _ in range(40):
    pend = [n for n in ops if n not in done]
    if not pend:
        break
    time.sleep(4)
    for n in pend:
        try:
            r = json.loads(call(["https://apis.roblox.com/assets/v1/operations/" + ops[n][0]]) or "{}")
        except Exception:
            continue
        if r.get("done"):
            resp = r.get("response", {})
            done.add(n)
            res[n] = {"assetId": resp.get("assetId"), "assetType": resp.get("assetType", ATYPE),
                      "moderation": (resp.get("moderationResult") or {}).get("moderationState"),
                      "sha256": ops[n][1], "error": r.get("error")}
# relecture de la moderation des envois encore en revue (etat lu sur l'asset lui-meme)
for n, v in res.items():
    if v.get("assetId") and v.get("moderation") != "Approved":
        try:
            r = json.loads(call(["https://apis.roblox.com/assets/v1/assets/%s" % v["assetId"]]) or "{}")
            v["moderation"] = (r.get("moderationResult") or {}).get("moderationState", v.get("moderation"))
            v["assetType"] = r.get("assetType", v.get("assetType"))
        except Exception:
            pass
json.dump(res, open(OUTJ, "w"), indent=1, sort_keys=True)
for n in names:
    print(n, res.get(n, {}).get("assetId"), res.get(n, {}).get("moderation"))
