#!/usr/bin/env python3
"""Construit les deux fichiers de place Roblox (XML) : build/ChipeOeufs.rbxlx (le jeu complet) et build/Hub.rbxlx (le hub, petit lieu),
à ouvrir dans Roblox Studio puis File > Publish to Roblox. Aucun outil externe requis. Usage : python3 build_place.py"""
import itertools, os, re
from xml.etree import ElementTree as ET

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "src")
ids = itertools.count()

def read(rel):
    return open(os.path.join(SRC, rel), encoding="utf-8").read()

def cdata(s):
    return "<![CDATA[" + s.replace("]]>", "]]]]><![CDATA[>") + "]]>"

def item(cls, name, source=None, children=(), extra=""):
    props = f'<string name="Name">{name}</string>' + extra
    if source is not None:
        props += f'<ProtectedString name="Source">{cdata(source)}</ProtectedString>'
    kids = "".join(children)
    return f'<Item class="{cls}" referent="RBX{next(ids)}"><Properties>{props}</Properties>{kids}</Item>'

SHARED = [("Config", "Config.lua"), ("Easing", "Easing.lua"), ("Cinema", "Cinema.lua"), ("VfxKit", "VfxKit.lua"), ("CinematicKit", "CinematicKit.lua"), ("Placement", "Placement.lua"), ("MapGeo", "MapGeo.lua"), ("Culling", "Culling.lua"), ("AssetReportUi", "AssetReportUi.lua"), ("Battle", "Battle.lua"), ("Layout", "Layout.lua"), ("Party", "Party.lua"),
          ("Spawn", "Spawn.lua"), ("SpawnGuard", "SpawnGuard.lua"), ("Raven", "Raven.lua"), ("Assets", "Assets.lua"), ("Reveal", "Reveal.lua"), ("Guard", "Guard.lua"), ("Traps", "Traps.lua"), ("Riddle", "Riddle.lua"), ("Castle", "Castle.lua"), ("Upgrade", "Upgrade.lua"),
          ("Odds", "Odds.lua"), ("HatchPlan", "HatchPlan.lua"), ("IntroPlan", "IntroPlan.lua"), ("TypeFx", "TypeFx.lua"), ("Calendar", "Calendar.lua"), ("Npc", "Npc.lua"), ("Rewards", "Rewards.lua"),
          ("KioskData", "KioskData.lua"), ("DecorData", "DecorData.lua"), ("HouseDecorData", "HouseDecorData.lua"), ("HouseLayout", "HouseLayout.lua"),  # lot 8B : kiosque, décor de carte, meubles
          ("ShopInfo", "ShopInfo.lua"), ("ShopData", "ShopData.lua"), ("Shop", "Shop.lua"), ("Season", "Season.lua"), ("SeasonData", "SeasonData.lua"),  # lot 16 : boutique, passe de combat
          ("Offers", "Offers.lua"), ("OffersData", "OffersData.lua"), ("SellersData", "SellersData.lua"), ("EggChoice", "EggChoice.lua"), ("ShopView", "ShopView.lua"),  # lot 18 : œufs garantis ; lot 16 : offres à l'écran, vendeurs PNJ
          ("Bestiary", "Bestiary.lua"), ("PetXp", "PetXp.lua"), ("BattleRewards", "BattleRewards.lua"),  # lots 11 et 12 : bestiaire, XP de pet, cartes de récompense
          ("Duel", "Duel.lua"), ("Ranked", "Ranked.lua"),  # lot 13 : duel local, ligues, remise de saison ; lot 14 : classé en direct (règles pures)
          ("Heist", "Heist.lua"), ("GuardAI", "GuardAI.lua"), ("ZoneIntro", "ZoneIntro.lua"), ("CastleHall", "CastleHall.lua"), ("Security", "Security.lua"), ("Defense", "Defense.lua"),  # missions vol/gardiens et Monde (purs) ; lot 22 : protections achetables (pur)
          ("BattleLayout", "BattleLayout.lua"),  # refonte du combat : disposition pure de la scène face à face
          ("Graphics", "Graphics.lua"),  # lot graphismes : lumière unifiée, styles d'arbres, sol, LOD (planificateur pur)
          ("BridgeKit", "BridgeKit.lua"), ("ZoneDecor", "ZoneDecor.lua"),  # passe 4 décor : ponts et pontons de bois (carte et hub), identité des zones (purs)
          ("Onboarding", "Onboarding.lua"),  # lot 17 : onboarding des 5 premières minutes (règles pures)
          ("Agenda", "Agenda.lua"),  # agenda : événements et récompenses à venir (pur)
          ("CalendarView", "CalendarView.lua"),  # retour Studio : modèle d'affichage visuel du calendrier (œufs, pets possibles, grand prix, espèces d'événement), pur
          ("ActivitiesData", "ActivitiesData.lua"), ("ActivitiesRules", "ActivitiesRules.lua"),  # lot 23 : activités (coffres, boss, couveuse) : données et règles pures
          ("LegacyCurrency", "LegacyCurrency.lua"),  # retours 6 : conversion en pièces des monnaies retirées (parchemins, plumes du calendrier, jetons de combat)
          ("Showcase", "Showcase.lua"),  # lot 17 (idée 3) : vitrine du pet du jour (règles pures, DataStore injecté)
          ("UiStyle", "UiStyle.lua"), ("DebugLog", "DebugLog.lua"), ("LogLine", "LogLine.lua"),  # graphismes 6 : style d'interface commun (pur) ; DebugLog : journal de démarrage (Studio ou Config.DEBUG_LOG) ; LogLine : warn court « [Module] message » sans spam
          ("EggAura", "EggAura.lua"),  # lot graphismes 4 : halos d'œufs et bulles de protection (pur)
          ("EnvAnim", "EnvAnim.lua"),  # lot 25 : environnement vivant (eau, vent, particules), logique pure
          ("EvolveLayout", "EvolveLayout.lua"),  # lot 17 (idée 2) : interface Évoluer, logique pure
          ("Evolution", "Evolution.lua"), ("LabelFocus", "LabelFocus.lua"),  # lot 17 (idée 2) : évolution des pets (règles pures)
          ("IconKeys", "IconKeys.lua"),  # thème icônes : clé PNG par espèce, œuf, PNJ (pur)
          ("PetAnim", "PetAnim.lua"),  # éclosion 3D : animation procédurale des pets par pièce (partie pure + pilote)
          ("PetAnimCurves", "PetAnimCurves.lua"), ("PetAnimMap", "PetAnimMap.lua"), ("PetAnimMotion", "PetAnimMotion.lua"),  # lot 19 (+ lot 20 : PetAnimMotion) : courbes de combat et espèce -> famille
          ("Hatch3DPlan", "Hatch3DPlan.lua"), ("PetRank", "PetRank.lua"),  # lot 20 : classement des pets (pur)
          ("UiIcons", "UiIcons.lua"), ("PetCards", "PetCards.lua"),  # retours Studio 4 : icônes dessinées (formes pures), cartes compactes des pets (pur)
          ("Trade", "Trade.lua"),  # lot 21 : échanges entre joueurs (règles pures)
          ("TourPlan", "TourPlan.lua"), ("TooltipsData", "TooltipsData.lua"), ("PetGaze", "PetGaze.lua"),  # lot 24 : visite guidée des 10 lieux, infobulles (purs)
          ("HatchFloor", "HatchFloor.lua"),  # éclosion 3D : plancher d'animation par joueur (règle pure, validée par le serveur)
          ("EggTimer", "EggTimer.lua"),  # audit perf serveur #12 : compte à rebours des œufs posés calculé par le client (pur)
          ("ArenaGate", "ArenaGate.lua"),  # refonte v3 : géométrie pure de l'entrée de l'arène (couloir, couronnes ouvertes, panneau)
          ("DailyDex", "DailyDex.lua")]  # 2026-12-16 : défi des espèces du jour (règles pures, serveur autoritaire)

# Garde-fou : un module en double dans SHARED créait deux ModuleScript du même nom (WaitForChild prend le premier au hasard), et un module de
# src/ReplicatedStorage absent de la liste manquerait dans la place. Les deux cas arrêtent la construction.
_names = [n for n, _ in SHARED]
assert len(_names) == len(set(_names)), "module en double dans SHARED : " + ", ".join(sorted({n for n in _names if _names.count(n) > 1}))
_missing = sorted(f for f in os.listdir(os.path.join(SRC, "ReplicatedStorage")) if f.endswith(".lua") and f not in {f2 for _, f2 in SHARED})
assert not _missing, "module(s) de src/ReplicatedStorage absent(s) de SHARED : " + ", ".join(_missing)

def shared():
    return item("ReplicatedStorage", "ReplicatedStorage", children=[
        item("Folder", "Shared", children=[item("ModuleScript", n, read("ReplicatedStorage/" + f)) for n, f in SHARED])])

def cfg_int(name):
    return int(re.search(name + r" = (\d+)", open(os.path.join(SRC, "ReplicatedStorage", "Config.lua"), encoding="utf-8").read()).group(1))

# StreamingEnabled : valeurs lues dans Config.Map.Streaming (source unique)
stream_on = re.search(r'Streaming = \{ Enabled = (true|false)', open(os.path.join(SRC, 'ReplicatedStorage', 'Config.lua'), encoding='utf-8').read()).group(1)
streaming = (f'<bool name="StreamingEnabled">{stream_on}</bool><int name="StreamingMinRadius">{cfg_int("MinRadius")}</int>'
             f'<int name="StreamingTargetRadius">{cfg_int("TargetRadius")}</int>')

def replicated_first():  # écran de chargement : s'exécute avant tout le reste, module pur à côté du script
    return item("ReplicatedFirst", "ReplicatedFirst", children=[
        item("LocalScript", "LoadingScreen", read("ReplicatedFirst/LoadingScreen.client.lua")),
        item("ModuleScript", "LoadingPlan", read("ReplicatedFirst/LoadingPlan.lua"))])

game_tree = [
    item("Workspace", "Workspace", extra=streaming),
    replicated_first(),
    shared(),
    item("ServerScriptService", "ServerScriptService", children=[
        item("Script", "Main", read("ServerScriptService/Main.server.lua")),
        item("Script", "DebugTaille", read("ServerScriptService/DebugTaille.server.lua")),  # lot taille 2 : diagnostic des tailles de pets (Studio seulement)
        item("ModuleScript", "Data", read("ServerScriptService/Data.lua")),
        item("ModuleScript", "Builder", read("ServerScriptService/Builder.lua")),
        item("ModuleScript", "Rules", read("ServerScriptService/Rules.lua")),
        item("ModuleScript", "Diag", read("ServerScriptService/Diag.lua")),
        item("ModuleScript", "HenQuest", read("ServerScriptService/HenQuest.lua")),
        item("ModuleScript", "Scenery", read("ServerScriptService/Scenery.lua")),
        item("ModuleScript", "Kiosk", read("ServerScriptService/Kiosk.lua")),  # lot 8B : kiosque central
        item("ModuleScript", "Textures", read("ServerScriptService/Textures.lua")),  # lot modèles texturés : résolution des décals de texture
        item("ModuleScript", "HubShop", read("ServerScriptService/HubShop.lua")),  # lot modèles texturés : boutique d'œufs et étals
        item("ModuleScript", "Sellers", read("ServerScriptService/Sellers.lua")),  # lot 16 : vendeurs PNJ
        item("ModuleScript", "Activities", read("ServerScriptService/Activities.lua")),  # lot 23 : activités secondaires (serveur)
        item("ModuleScript", "PvpLive", read("ServerScriptService/PvpLive.lua")),  # lot 14 : transport du classé en direct (désactivé par défaut)
        item("ModuleScript", "Decor", read("ServerScriptService/Decor.lua")),  # lot 8B : décor de carte (lots 15 à 17)
        item("ModuleScript", "HouseDecor", read("ServerScriptService/HouseDecor.lua")),  # lot 8B : meubles des maisons (lots 18 et 19)
        item("ModuleScript", "TradeSys", read("ServerScriptService/TradeSys.lua")),  # lot 21 : échanges entre joueurs (serveur)
        item("ModuleScript", "Protections", read("ServerScriptService/Protections.lua")),  # lot 22 : protections de base achetables (pièces + Robux)
        item("ModuleScript", "AntiTeleport", read("ServerScriptService/AntiTeleport.lua")),  # audit sécurité : règles pures du contrôle de déplacement
        item("ModuleScript", "Telemetry", read("ServerScriptService/Telemetry.lua")),  # lot 9 : mesures AnalyticsService
        item("ModuleScript", "ReturnNotice", read("ServerScriptService/ReturnNotice.lua"))]),  # 2026-12-16 : notification de retour (logique pure, NON branchée, aucun envoi)
    item("StarterPlayer", "StarterPlayer", children=[
        item("StarterPlayerScripts", "StarterPlayerScripts", children=[
            item("LocalScript", "Client", read("StarterPlayerScripts/Client.client.lua")),
            item("LocalScript", "Animations", read("StarterPlayerScripts/Animations.client.lua")),
            item("LocalScript", "Cinematics", read("StarterPlayerScripts/Cinematics.client.lua")),
            item("LocalScript", "Ambience", read("StarterPlayerScripts/Ambience.client.lua")),
            item("LocalScript", "Culling", read("StarterPlayerScripts/Culling.client.lua")),
            item("LocalScript", "LightLod", read("StarterPlayerScripts/LightLod.client.lua")),  # lot graphismes : au plus 4 PointLight allumées, effets lointains coupés
            item("LocalScript", "EggAura", read("StarterPlayerScripts/EggAura.client.lua")),  # lot graphismes 4 : halos d'œufs, bulles de protection (aucune PointLight)
            item("LocalScript", "EnvAnim", read("StarterPlayerScripts/EnvAnim.client.lua")),  # lot 25 : environnement vivant (client seulement)
            item("LocalScript", "Tooltips", read("StarterPlayerScripts/Tooltips.client.lua")),  # lot 24 : infobulles (survol, appui long, manette)
            item("LocalScript", "UiGuard", read("StarterPlayerScripts/UiGuard.client.lua")),  # menus v4 : garde-fou des décors d'interface translucides orphelins
            item("ModuleScript", "CurrencyBadge", read("StarterPlayerScripts/CurrencyBadge.lua")),  # menus v4 : écusson de monnaie dessiné (requis par Client)
            item("ModuleScript", "UiKit", read("StarterPlayerScripts/UiKit.lua")),  # retours Studio 4 : rendu des icônes dessinées, œufs de boutique, cadre v4 (requis par Client)
            item("LocalScript", "PetGaze", read("StarterPlayerScripts/PetGaze.client.lua")),  # lot 26 : regard des pets vers le joueur proche (client seulement)
            item("LocalScript", "ProtectionsUi", read("StarterPlayerScripts/ProtectionsUi.client.lua")),  # lot 22 : boutique des protections (menu de la base)
            item("LocalScript", "ArenaEntry", read("StarterPlayerScripts/ArenaEntry.client.lua")),  # refonte v3 : colisée estompé quand la caméra est dans l'entrée
            item("ModuleScript", "RevealFx", read("StarterPlayerScripts/RevealFx.lua")),
            item("ModuleScript", "SlotFx", read("StarterPlayerScripts/SlotFx.lua")),
            item("ModuleScript", "BattleUi", read("StarterPlayerScripts/BattleUi.lua")),
            item("ModuleScript", "BattleIntro", read("StarterPlayerScripts/BattleIntro.lua")),  # lot 10 (branché plus tard)
            item("ModuleScript", "BattleScene", read("StarterPlayerScripts/BattleScene.lua")),  # refonte du combat : scène face à face
            item("ModuleScript", "HatchFx", read("StarterPlayerScripts/HatchFx.lua")),
            item("ModuleScript", "Hatch3D", read("StarterPlayerScripts/Hatch3D.lua")),  # éclosion 3D : scène ViewportFrame, file, passage
            item("LocalScript", "PetAnimWorld", read("StarterPlayerScripts/PetAnimWorld.client.lua")),  # éclosion 3D : pets du monde animés par pièce
            item("ModuleScript", "TypeFx", read("StarterPlayerScripts/TypeFx.lua")),
            item("ModuleScript", "BaseUpgradeFx", read("StarterPlayerScripts/BaseUpgradeFx.lua")),
            item("ModuleScript", "HenUi", read("StarterPlayerScripts/HenUi.lua")),
            item("ModuleScript", "EvolveUi", read("StarterPlayerScripts/EvolveUi.lua")),  # lot 17 (idée 2) : écran Évoluer
            item("ModuleScript", "TradeUi", read("StarterPlayerScripts/TradeUi.lua")),  # lot 21 : interface des échanges
            item("ModuleScript", "ActivitiesUi", read("StarterPlayerScripts/ActivitiesUi.lua")),  # lot 23 : panneau Activités, barre du boss
            item("ModuleScript", "CalendarUi", read("StarterPlayerScripts/CalendarUi.lua")),  # retour Studio : écran visuel du calendrier (Bonus > Calendrier)
            item("ModuleScript", "CalendarOpenFx", read("StarterPlayerScripts/CalendarOpenFx.lua")),  # 2026-12-16 : ouverture d'œuf au jour du calendrier récupéré
            item("ModuleScript", "CoinIcon", read("StarterPlayerScripts/CoinIcon.lua"))])]),
]

hub_tree = [
    item("Workspace", "Workspace", extra='<bool name="StreamingEnabled">false</bool>'),
    replicated_first(),
    shared(),
    item("ServerScriptService", "ServerScriptService", children=[
        item("Script", "Hub", read("Hub/ServerScriptService/Hub.server.lua")),
        item("ModuleScript", "HubWorld", read("Hub/ServerScriptService/HubWorld.lua"))]),
    item("StarterPlayer", "StarterPlayer", children=[
        item("StarterPlayerScripts", "StarterPlayerScripts", children=[
            item("LocalScript", "HubClient", read("Hub/StarterPlayerScripts/HubClient.client.lua"))])]),
]

def write(name, tree):
    xml = ('<?xml version="1.0" encoding="utf-8"?>\n'
           '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
           '<Meta name="ExplicitAutoJoints">true</Meta>\n' + "\n".join(tree) + "\n</roblox>\n")
    ET.fromstring(xml.encode("utf-8"))  # lève une erreur si le XML est invalide
    out = os.path.join(ROOT, "build", name)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, "w", encoding="utf-8", newline="\n").write(xml)
    print("écrit", os.path.relpath(out, ROOT), f"({len(xml)//1024} Ko)")

write("ChipeOeufs.rbxlx", game_tree)
write("Hub.rbxlx", hub_tree)
