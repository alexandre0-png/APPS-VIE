#!/usr/bin/env python3
"""Simulation d'économie (tests/Economy.lua, joueur-robot, temps de jeu ACTIF), lot 9.
Usage : python3 roblox/tools/sim_economy.py [mode] [heures]
  rythme [300] [N] : jalons des graines 1 à N (5 par défaut ; premier pet par rareté, niveaux de maison, première éclosion), jeu réel
                  (boutique seule, aucune vente aléatoire), espèces actuelles ; graines 1 à 5 = tests/run.luau, au-delà = contrôle de robustesse
  reel [300] [N] : alias de rythme (jeu réel)
  proj [720] [N] : même chose avec la projection du lot 11 (espèces virtuelles pour Peu commun, Secret, Exclusif, Divin)
  ref [300] [N]  : ancien calibrage AVEC le flux de référence (lots 8A à 16, tapis retiré du jeu), pour comparaison seulement
  bonus         : gains de progression (premier Légendaire / Mythique) de la potion et du pass Chance cumulés (BOOST_CAP)
  vol [240] [proj] : canal de vol (mission vol/gardiens) : jalons avec Gus, Mara, Zed (délais par joueur, réussite, verrou de rareté Heist),
                  premier œuf Légendaire / Mythique OBTENU PAR LE VOL, et variante « œufs volés tous revendus » (plafond Heist.sellValue)
  prix          : REGLE (3) : temps de gain en pièces de chaque article de Config.PRICING pour 3 profils (débutant, milieu = après 10 h,
                  avancé = après 100 h), rapport au « temps Robux » et bloc Lua à recopier dans Config.PRICING ; jeu réel (boutique seule,
                  sans flux de référence) et projection du lot 11, comme tests/run.luau depuis le lot Mythique
Mêmes conversions Luau -> Lua que run_tests.py (module lupa)."""
import os, sys, re, statistics
from lupa import LuaRuntime

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
rd = lambda p: open(os.path.join(ROOT, p), encoding="utf-8").read()


def conv(src):  # affectations composées Luau -> Lua (commentaire de fin de ligne gardé hors de la parenthèse)
    out = []
    for line in src.split("\n"):
        m = re.match(r"^(\s*)([A-Za-z_][\w.\[\]\"']*)\s*([+\-*/%^])=\s*(.+?)\s*$", line)
        if m and not line.lstrip().startswith("--"):
            ind, lhs, op, rhs = m.groups()
            com = ""
            cut = rhs.find(" --")
            if cut >= 0:
                rhs, com = rhs[:cut].rstrip(), rhs[cut:]
            line = f"{ind}{lhs} = {lhs} {op} ({rhs}){com}"
        out.append(line)
    return "\n".join(out)


lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("Color3 = { fromRGB = function(r,g,b) return {R=r/255,G=g/255,B=b/255} end }")
lua.globals().src = {k: conv(rd(v)) for k, v in {"c": "roblox/src/ReplicatedStorage/Config.lua", "r": "roblox/src/ServerScriptService/Rules.lua", "e": "roblox/tests/Economy.lua", "h": "roblox/src/ReplicatedStorage/Heist.lua"}.items()}
lua.execute("Config = load(src.c)() ; Rules = load(src.r)().new(Config) ; E = load(src.e)() ; Heist = load(src.h)()")
G = lua.globals()
C = G.Config


def sim(hours, **o):
    return G.E.simulate(C, G.Rules, hours * 60, lua.table(**o))


def fmt(s):
    if s is None:
        return "-"
    s = int(s)
    if s < 3600:
        return f"{s // 60}m{s % 60:02d}"
    if s < 172800:
        return f"{s / 3600:.1f}h"
    return f"{s / 86400:.1f}j"


mode = sys.argv[1] if len(sys.argv) > 1 else "rythme"
if mode in ("rythme", "proj", "reel", "ref"):
    hours = float(sys.argv[2]) if len(sys.argv) > 2 else (720 if mode == "proj" else 300)
    nseeds = int(sys.argv[3]) if len(sys.argv) > 3 else 5
    for seed in range(1, nseeds + 1):
        L = sim(hours, seed=seed, projected=(mode == "proj"), stream=(mode == "ref"))
        pets = " ".join(f"r{i}:{fmt(L.firstPetTier[i])}" for i in range(1, 11) if L.firstPetTier[i])
        house = " ".join(f"{i}:{fmt(L.baseLevelAt[i])}" for i in range(2, 9) if L.baseLevelAt[i])
        print(f"graine {seed} : 1re éclosion {fmt(L.firstHatch)} | pets {pets} | maison {house} | revenu final {L.final.income:,.0f}/s")
    print("cibles : éclosion 10-15 s ; Rare 3 min ; Épique 15 min ; Légendaire 1h30-2h ; Mythique 6-10 h ; Ultra Rare 2-3 j ; Secret 1-2 semaines ; Divin 12-19 j (prix fixe en boutique, décision utilisateur)")
    print("maison : niv.2 3 min ; 3 12 min ; 4 40 min ; 5 2 h ; 6 6 h ; 7 ≈ 2 j ; 8 ≈ 10 j")
elif mode == "bonus":
    def mean(**o):
        t5 = t6 = 0
        for seed in range(1, 6):
            L = sim(14, seed=seed, **o)
            t5 += L.firstPetTier[5] or 1e6
            t6 += L.firstPetTier[6] or 1e6
        return t5 / 5, t6 / 5
    b = mean()
    for name, o in (("potion + pass Chance", dict(potion=True, lucky=True)),):
        m = mean(**o)
        print(f"{name} : premier Légendaire {fmt(m[0])} ({(b[0] / m[0] - 1) * 100:+.1f} %), premier Mythique {fmt(m[1])} ({(b[1] / m[1] - 1) * 100:+.1f} %)")
    print(f"référence (sans bonus) : Légendaire {fmt(b[0])}, Mythique {fmt(b[1])} ; plafond du cumul : +{C.BOOST_CAP.gain * 100:.0f} %")
elif mode == "vol":
    # Hypothèses (audit C, D.3) : Gus dès 1 min (cycle 35 s, réapparition 20-32 s, réussite 0,9) ; Mara dès 5 min (chapitre 3 ; cycle = délai par joueur,
    # réussite 0,5) ; Zed 10 min après le premier pet Épique (chapitre 6 ; cycle = délai par joueur, réussite 0,35). Nids NON partagés (majorant).
    hours = float(sys.argv[2]) if len(sys.argv) > 2 else 240
    lua.execute('''
    function theftSpec(sell)
      local H = Heist
      local sellFn = sell and function(t) return true end or nil
      return {
        { terr = "gusNW", unlock = function(t, log) return t >= 60 end, cycle = 35, p = 0.9, heist = H, sell = sellFn },
        { terr = "mara", unlock = function(t, log) return t >= 300 end, cycle = math.max(60, H.CFG.cooldown.mara), p = 0.5, heist = H, sell = sellFn },
        { terr = "zed", unlock = function(t, log) return log.firstPetTier[4] ~= nil and t >= 600 end, cycle = math.max(60, H.CFG.cooldown.zed), p = 0.35, heist = H, sell = sellFn },
      }
    end
    function runVol(hours, seed, kind, proj)
      local o = { seed = seed, projected = proj }
      if kind == "vol" then o.theft = theftSpec(false) elseif kind == "vend" then o.theft = theftSpec(true) end
      return E.simulate(Config, Rules, hours * 60, o)
    end
    ''')
    def med(v):
        v = [x for x in v if x]
        return fmt(statistics.median(v)) if v else "-"
    proj = len(sys.argv) > 3 and sys.argv[3] == "proj" # projection du bestiaire complet (10 raretés publiées, comme en jeu avec Bestiary.lua)
    print("bestiaire : " + ("projection 10 raretés (Economy.projectedPets)" if proj else "Config seul (18 espèces historiques, 6 raretés publiées)"))
    for kind, label in (("base", "économie pure (sans vol)"), ("vol", "avec vol (œufs éclos)"), ("vend", "avec vol, œufs volés revendus")):
        rows = [G.runVol(hours, sd, kind, proj) for sd in range(1, 6)]
        pt = lambda i: med([L.firstPetTier[i] for L in rows])
        th = lambda i: med([(L.firstTheftTier[i] if L.firstTheftTier else None) for L in rows])
        hs = lambda i: med([L.baseLevelAt[i] for L in rows])
        print(f"{label:34s} | pet r4 {pt(4):>6} r5 {pt(5):>6} r6 {pt(6):>6} r7 {pt(7):>6} | VOL r5 {th(5):>6} r6 {th(6):>6} | maison 4 {hs(4):>6} 5 {hs(5):>6} 6 {hs(6):>6} 7 {hs(7):>6}")
        if kind == "vol":
            for sd, L in zip(range(1, 6), rows):
                ft = L.firstTheftTier
                print(f"   graine {sd} : 1er Légendaire volé {fmt(ft[5] if ft else None)}, 1er Mythique volé {fmt(ft[6] if ft else None)}, vols réussis {L.theftCount or 0}")
    print("cibles (décision utilisateur 2026-12-10) : Légendaire par le vol 1,5-2,5 h ; Mythique par le vol 5-8 h ; économie pure inchangée")
elif mode == "prix":
    items = sorted([(k, v) for k, v in C.PRICING.items() if v.coinCost], key=lambda kv: kv[1].tier)
    costs = [v.coinCost for _, v in items]
    k = C.PRICING_REF.secondsPerRobux
    print(f"temps Robux : {k:.2f} s de revenu par R$ (Sac de pièces : {C.COIN_PACK_MINUTES} min pour {C.PRODUCTS.CoinPack.robux} R$)")
    res = {}
    for prof, start in (("beginner", 0), ("mid", 10 * 3600), ("advanced", 100 * 3600)):
        per = [[] for _ in items]
        for seed in range(1, 6):
            L = sim(start / 3600 + 30 * 24, seed=seed, projected=True, stream=False, afford=lua.table(*costs), affordFrom=start)
            for i in range(len(items)):
                per[i].append(L.afford[i + 1])
        res[prof] = per
        for i, (name, v) in enumerate(items):
            tr = v.robuxCost * k
            ratios = "/".join(f"{x / tr:.1f}" if x else "-" for x in per[i])
            print(f"{prof:9s} {name:13s} {v.robuxCost:5d} R$ = {fmt(tr)} ; {v.coinCost:,.0f} pièces ({v.where}) : {' / '.join(fmt(x) for x in per[i])} (x{ratios})")
    print("\nbloc Config.PRICING (médianes) :")
    for i, (name, v) in enumerate(items):
        meds = {p: int(statistics.median([x or 0 for x in res[p][i]])) for p in res}
        print(f"\t{name} = {{ ... timeToAffordCoin = {{ beginner = {meds['beginner']}, mid = {meds['mid']}, advanced = {meds['advanced']} }} }},")
else:
    print(__doc__)
