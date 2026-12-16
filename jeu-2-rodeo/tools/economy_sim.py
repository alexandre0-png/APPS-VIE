#!/usr/bin/env python3
"""Simulation economique de Rodeo (WILD RUSH) : constantes proposees + 6 simulations + tableaux de coherence.

Source unique des chiffres cites dans obsidian-studio/Jeux/Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md.
Python 3 standard, aucune dependance. Reproductible : graine fixe (SEED).

Usage :
    python3 tools/economy_sim.py            # toutes les sections
    python3 tools/economy_sim.py --section levels
Sections : constants, runs, crates, zoo, offline, balance, rarity, levels, sims, global, luasync, retention, all
(luasync : verifie que le bloc V2 de src/ReplicatedStorage/WildRush/ProgressionTables.lua = LEVELS ci-dessous ; code retour 1 sinon ;
 `--section luasync --write` reecrit le bloc)

Conventions : 1 metre affiche = 1 stud (comme le jeu). Une exploration = cycle complet de 3 min (lancement, course,
resultats, retour), donc 20 explorations par heure de jeu actif (hypothese du cahier PROGRESSION V2).
"""
import math
import os
import random
import sys

SEED = 20261211
MC_PLAYERS = 400  # joueurs simules par profil pour le Monte-Carlo de progression
RUN_CYCLE_MIN = 3.0  # minutes par exploration (cycle complet)
RUNS_PER_HOUR = 60 / RUN_CYCLE_MIN

# --------------------------------------------------------------------------------------------------------------------
# 1. ILES (ordre de l'utilisateur) et multiplicateurs
# --------------------------------------------------------------------------------------------------------------------
ISLANDS = ["Savane", "Jungle", "Montagne", "Neige", "Antique"]
DEX_OF = {"Savane": "Savanna", "Jungle": "Jungle", "Montagne": "Glacier", "Neige": "Polar",
          "Antique": "Olympus + GreatWall"}
RUN_MULT = {"Savane": 1.0, "Jungle": 1.4, "Montagne": 1.9, "Neige": 2.5, "Antique": 3.2}  # pieces de course
ZOO_ISLAND = {"Savane": 1.0, "Jungle": 1.2, "Montagne": 1.45, "Neige": 1.7, "Antique": 2.0}  # revenu d'habitat
COST_ISLAND = {"Savane": 1.0, "Jungle": 1.5, "Montagne": 2.2, "Neige": 3.0, "Antique": 4.0}  # cout d'amelioration
DIFFICULTY = {"Savane": 1.0, "Jungle": 0.92, "Montagne": 0.85, "Neige": 0.80, "Antique": 0.75}  # distance a niveau egal
# Seconde chance EN PIECES (lot 8, D4 validee) : une par course, compte dans la limite de 3 revives. Proposition de
# l'utilisateur 1 000 / 3 000 / 8 000 / 20 000 / 50 000 ; valeur retenue apres `--section secondchance` (SecondChance.COSTS).
SECOND_CHANCE_PROPOSED = {"Savane": 1000, "Jungle": 3000, "Montagne": 8000, "Neige": 20000, "Antique": 50000}
SECOND_CHANCE_COST = {"Savane": 1000, "Jungle": 3500, "Montagne": 6000, "Neige": 12000, "Antique": 20000}

# --------------------------------------------------------------------------------------------------------------------
# 2. RARETES D'ESPECE
# --------------------------------------------------------------------------------------------------------------------
RARITIES = ["Commun", "Peu commun", "Rare", "Epique", "Legendaire"]
SPAWN_WEIGHT = {"Commun": 60, "Peu commun": 25, "Rare": 10, "Epique": 4, "Legendaire": 1}  # Spawner.RarityWeights
CAPTURE_REWARD = {"Commun": 25, "Peu commun": 40, "Rare": 60, "Epique": 100, "Legendaire": 200}  # x RUN_MULT
REPEAT_FACTOR = 0.25  # ancien GameConfig.RepeatRewardFactor (supprime ; variante deja possedee)
ZOO_BASE_H = {"Commun": 24, "Peu commun": 36, "Rare": 60, "Epique": 96, "Legendaire": 156}  # pieces/h, niveau 1
UPGRADE_BASE = {"Commun": 80, "Peu commun": 120, "Rare": 200, "Epique": 320, "Legendaire": 520}
CAPTURE_DIFF = {"Commun": 2, "Peu commun": 3, "Rare": 4, "Epique": 5, "Legendaire": 5}  # defaut (Catalog.Capture)

# --------------------------------------------------------------------------------------------------------------------
# 3. ESPECES PAR ILE (rarete ; difficulte de capture si differente du defaut). Savane et Jungle = Catalog.lua actuel.
# --------------------------------------------------------------------------------------------------------------------
SPECIES = {
    "Savane": [("Buffle", "Commun", 2), ("Zebre", "Commun", 2), ("Girafe", "Peu commun", 3),
               ("Autruche", "Peu commun", 3), ("Hyene", "Peu commun", 3), ("Elephant", "Rare", 4),
               ("Vautour", "Rare", 4), ("Leopard", "Rare", 4), ("Lion", "Epique", 5), ("Guepard", "Epique", 5)],
    "Jungle": [("Gorille", "Commun", 2), ("Sanglier", "Commun", 2), ("Crocodile", "Commun", 2),
               ("Toucan", "Commun", 2), ("Perroquet", "Commun", 2), ("Hippopotame", "Peu commun", 3),
               ("Rhinoceros", "Rare", 4), ("Tigre", "Rare", 4), ("Jaguar", "Rare", 4), ("Anaconda", "Rare", 4)],
    "Montagne": [("Chevre", "Commun", 2), ("Lama", "Commun", 2), ("Renard", "Commun", 2),
                 ("Loup", "Peu commun", 3), ("Yak", "Peu commun", 3), ("Elan", "Peu commun", 3),
                 ("Ours", "Rare", 4), ("Lynx", "Rare", 4), ("Aigle", "Epique", 5)],
    "Neige": [("Phoque", "Commun", 2), ("Renard arctique", "Commun", 2), ("Renne", "Commun", 2),
              ("Lievre", "Commun", 2), ("Manchot royal", "Peu commun", 3), ("Morse", "Peu commun", 3),
              ("Boeuf musque", "Peu commun", 3), ("Manchot empereur", "Rare", 4), ("Harfang", "Rare", 4),
              ("Ours polaire", "Epique", 5)],
    "Antique": [("Biche", "Commun", 2), ("Cheval", "Commun", 2), ("Singe", "Commun", 2), ("Coq", "Commun", 2),
                ("Tortue", "Peu commun", 3), ("Grue", "Peu commun", 3), ("Pangolin", "Peu commun", 3),
                ("Panda", "Rare", 4), ("Minotaure", "Epique", 5), ("Kirin", "Epique", 5),
                ("Hydre", "Legendaire", 5), ("Dragon chinois", "Legendaire", 5)],
}

# --------------------------------------------------------------------------------------------------------------------
# 4. VARIANTES (apparences d'une meme espece) : 9 par espece = 1 Normale, 2 Insolites, 3 Rares, 2 Precieuses, 1 Mythique
# --------------------------------------------------------------------------------------------------------------------
VAR_TIERS = ["Normale", "Insolite", "Rare", "Precieuse", "Mythique"]
VAR_COUNT = {"Normale": 1, "Insolite": 2, "Rare": 3, "Precieuse": 2, "Mythique": 1}
VAR_BASE = {"Normale": 100, "Insolite": 40, "Rare": 15, "Precieuse": 5, "Mythique": 1}  # GameConfig.Variants.RarityBase
VAR_GAIN_OLD = {"Normale": 0, "Insolite": 1, "Rare": 3, "Precieuse": 8, "Mythique": 20}  # actuel
VAR_GAIN = {"Normale": 0, "Insolite": 0.5, "Rare": 1.0, "Precieuse": 1.5, "Mythique": 2.0}  # propose
VAR_REWARD = {"Normale": 1, "Insolite": 1.5, "Rare": 2, "Precieuse": 4, "Mythique": 10}
VAR_ZOO = {"Normale": 0.0, "Insolite": 0.03, "Rare": 0.06, "Precieuse": 0.10, "Mythique": 0.20}  # bonus d'habitat
VAR_ZOO_CAP = 0.50
VAR_RAMP = 6000  # GameConfig.Variants.RampDistance
VAR_CARRY = 0.25

# --------------------------------------------------------------------------------------------------------------------
# 5. COURSE
# --------------------------------------------------------------------------------------------------------------------
# --- Gains de course AVANT la decision D11 : reference de calibrage uniquement (le total moyen des caisses d'argent
# doit rester celui-ci, voir legacy_income). Plus aucun paiement au metre, aux captures ni de pieces au sol dans le jeu.
LEGACY_COIN_PER_M = 0.08  # bonus de distance (x RUN_MULT) ; plafond 5 000 m
LEGACY_DIST_CAP = 5000
LEGACY_TRACK_COINS_PER_KM = 35  # pieces posees sur la piste (groupes de 3 a 5)
# --- D11 : gains de course = CAISSES D'ARGENT (Economy.CONFIG, GameConfig.CrateChance) ---
CRATE_BASE = 30  # pieces d'une caisse en Savane au depart (facteur de distance 1)
CRATES_PER_KM = 6  # caisses posees par 1 000 m (densite nominale ; la generation vise cette valeur)
CRATE_COLLECT = 0.6  # part des caisses posees traversees en moyenne (hypothese : meme taux pour tous les profils)
CRATE_FACTOR_MAX = 2.5  # facteur de distance : 1 au depart, lineaire jusqu'a 2,5 a CRATE_RAMP metres, puis borne
CRATE_RAMP = 1500
RUN_CAP_BASE = 2000  # garde-fou serveur par course (x multiplicateur d'ile), Economy.MaxCoinsPerRunBase
MISSION_REWARD = 40  # mission en partie (x RUN_MULT)
REACH_PER_KM = 6  # animaux atteignables (candidats au lasso) par 1 000 m
# CAPTURE_EVERY_M : remplace par PROFILES[...]["swap_m"] (la colere impose ~1 changement / 500 m ; les bons joueurs changent plus souvent)
CRATE_CLASSIC_PER_KM = 1.5  # caisses classiques posees sur la piste par 1 000 m

PROFILES = {
    # dist : distance moyenne d'une course reussie sur la Savane ; fail : part des courses ratees (< 400 m) ;
    # pick : part des pieces/caisses ramassees (ancien modele, reference de calibrage) ; skill : bonus de reussite du lasso ; missions : missions en partie / course
    "Debutant": {"dist": 1000, "fail": 0.30, "pick": 0.45, "skill": 0.00, "missions": 0.4, "boss": 0.35, "swap_m": 450},
    "Intermediaire": {"dist": 2000, "fail": 0.15, "pick": 0.60, "skill": 0.10, "missions": 0.8, "boss": 0.50, "swap_m": 350},
    "Avance": {"dist": 3400, "fail": 0.08, "pick": 0.75, "skill": 0.20, "missions": 1.2, "boss": 0.65, "swap_m": 280},
}
# joueur du chemin principal : son profil evolue avec l'ile
MAIN_PATH = {"Savane": "Debutant", "Jungle": "Intermediaire", "Montagne": "Intermediaire", "Neige": "Avance",
             "Antique": "Avance"}

# --------------------------------------------------------------------------------------------------------------------
# 6. CAISSES (gratuites, jamais vendues). Contenu tire au hasard avec probabilites PUBLIEES.
# --------------------------------------------------------------------------------------------------------------------
# (probabilite, type, valeur). Pieces = montant moyen x RUN_MULT de l'ile (fourchette +-30 % affichee).
# XP = points de saison. Boost : "course" = +25 % de pieces sur 3 explorations ; "zoo" = +25 % de revenus pendant 1 h.
CRATES = {
    "Classique": [(0.80, "pieces", 15), (0.12, "xp", 20), (0.08, "boost_course", 1)],
    "Amelioree": [(0.70, "pieces", 50), (0.15, "xp", 60), (0.10, "boost_course", 1), (0.05, "deco_commune", 1)],
    "Rare": [(0.60, "pieces", 150), (0.15, "boost_zoo", 1), (0.15, "deco_commune", 1), (0.10, "deco_rare", 1)],
    "Epique": [(0.50, "pieces", 400), (0.20, "deco_rare", 1), (0.20, "boost_double", 1), (0.10, "skin_caisse", 1)],
    "Legendaire": [(1.00, "pieces", 1000), (1.00, "deco_rare", 1), (0.25, "skin_caisse", 1)],
}
DECO_VALUE = {"deco_commune": 120, "deco_rare": 500}  # valeur en pieces equivalente (prix boutique moyen)
BOOST_RUN_VALUE = 0.25 * 3  # +25 % sur 3 courses = 0,75 course de pieces
BOOST_ZOO_VALUE_H = 0.25  # +25 % du revenu horaire du zoo

# --------------------------------------------------------------------------------------------------------------------
# 7. ZOO
# --------------------------------------------------------------------------------------------------------------------
LEVEL_MULT = [1.0, 1.5, 2.0, 2.6, 3.2, 3.9, 4.6, 5.4, 6.3]  # niveaux 1..9
# Courbe allegee (IMPL-HABITATS-NIVEAUX) : avant {2: 1, 3: 2, 4: 3.5, 5: 6, 6: 10, 7: 16, 8: 25, 9: 40} (x103,5 au total).
# Recopie dans ZooIncome.COST_FACTOR (verifie par --section luasync).
COST_FACTOR = {2: 1, 3: 2, 4: 3, 5: 4.5, 6: 6.5, 7: 9, 8: 13, 9: 18}
COST_FACTOR_OLD = {2: 1, 3: 2, 4: 3.5, 5: 6, 6: 10, 7: 16, 8: 25, 9: 40}
LEVEL_CAP = {"Savane": 3, "Jungle": 5, "Montagne": 6, "Neige": 7, "Antique": 8}  # ile atteinte -> niveau max d'habitat
LEVEL_CAP_ALL_DONE = 9
OFFLINE_CAP_H = 4  # plafond hors ligne (cahier de l'utilisateur)
OFFLINE_EFFICIENCY = 0.5  # hors ligne : moitie du rythme en ligne
SERVICES = {  # bonus de revenu de TOUT le zoo, 3 niveaux : (cout, bonus cumule), ile minimale
    "Snacks": ([(500, 0.03), (1500, 0.05), (4000, 0.08)], "Savane"),
    "Toilettes et proprete": ([(450, 0.02), (1350, 0.04), (3500, 0.06)], "Savane"),
    "Souvenirs": ([(900, 0.03), (2700, 0.05), (7000, 0.08)], "Jungle"),
    "Studio photo": ([(1400, 0.03), (4200, 0.05), (10000, 0.08)], "Montagne"),
}
SERVICES_CAP = 0.30
DECOR_PER_POINT = 0.0025
DECOR_CAP = 0.15
VAULT = [(4, 0), (5, 6000), (6, 20000)]  # coffre du zoo : plafond hors ligne (h), cout ; 5 h des la Montagne, 6 h a la Neige

# --------------------------------------------------------------------------------------------------------------------
# 8. MISSIONS QUOTIDIENNES / HEBDOMADAIRES, CALENDRIER
# --------------------------------------------------------------------------------------------------------------------
DAILY_REWARD = 100  # x RUN_MULT, 3 par jour ; les 3 -> caisse Rare
WEEKLY_REWARD = 400  # x RUN_MULT, 5 par semaine ; 4/5 -> caisse Epique ; 5/5 -> caisse Legendaire
CALENDAR = {  # jour -> recompense (30 jours, cumulatif, x RUN_MULT pour les pieces)
    "jours ordinaires (20)": ("pieces", 100),
    "jours 3, 9, 15, 21, 27": ("caisse", "Amelioree"),
    "jours 5, 10, 20, 25": ("caisse", "Rare"),
    "jours 7 et 22": ("boost", "zoo"),
    "jour 14": ("caisse", "Epique"),
    "jour 30": ("caisse", "Legendaire"),
}

# --------------------------------------------------------------------------------------------------------------------
# 9. RECOMPENSES DE VALIDATION DE NIVEAU (x RUN_MULT) ; niveau 5 = boss final (premiere victoire)
# --------------------------------------------------------------------------------------------------------------------
LEVEL_REWARD = [150, 250, 400, 600, 1500]

# --------------------------------------------------------------------------------------------------------------------
# 9 bis. EXPLORATION VALIDE (retours v103, IMPL-RETOURS3-EXPLORATIONS) : une course ne compte comme exploration (objectif
# « Explorations » et « courses sans seconde chance ») que si elle atteint ce seuil (m), par ile et par niveau courant.
# Le seuil monte avec l'ile et le niveau : pas de farm en 5 s. Savane 1 tres bas (intro guidee : presque tout compte).
# Recopie dans ProgressionTables.ExploreMinDistance (verifie par --section luasync).
# --------------------------------------------------------------------------------------------------------------------
EXPLORE_MIN = {
    "Savane": [150, 200, 250, 250, 300],
    "Jungle": [300, 300, 350, 350, 400],
    "Montagne": [350, 350, 400, 400, 450],
    "Neige": [400, 400, 450, 450, 500],
    "Antique": [450, 450, 500, 500, 500],
}
LEVEL_CRATE = [None, "Amelioree", "Rare", "Rare", "Legendaire"]

# --------------------------------------------------------------------------------------------------------------------
# 10. OBJECTIFS DES 25 NIVEAUX. Compteurs PAR ILE. (type, cible, parametre)
# --------------------------------------------------------------------------------------------------------------------
# EXPL cumul d'explorations sur l'ile ; SEEN especes decouvertes (rencontrees) ; CAPT especes capturees ;
# RIDE n animaux differents montes dans UNE exploration ; DISTRUNS cible explorations >= param m ;
# SURV une exploration >= param s ; SWAPRUNS cible explorations avec >= param changements ; CLEAN explorations sans
# seconde chance ; VAR variantes non normales ; COINS pieces gagnees en course sur l'ile ; HAB cible habitats de l'ile
# au niveau >= param ; BOSS boss final vaincu.
# Ameliorations d'habitats (IMPL-HABITATS-NIVEAUX, d'apres le wiki : les ameliorations d'habitats sont le coeur du passage) :
# HUP cible = somme des ameliorations des habitats de l'ile (somme niveau - 1) ; HLV (espece Lua, niveau) = habitat d'une
# espece precise au niveau >= param. Savane 1-3 : une seule amelioration simple (Buffle niveau 2) pour ne pas bloquer
# l'intro. Les explorations ne baissent PAS (demande utilisateur v103 : plus d'explorations) : les habitats s'ajoutent.
LEVELS = {
    # Retour v95 (R12 + complement) : intro RAIDE (Savane 1-3 en quelques courses, objectifs courts et clairs), puis
    # nettement plus long : chaque ile apres la Savane demande ~3,5 fois plus d'explorations qu'avant (V2), pieces x3,
    # explorations longues x2. Especes : la Savane suit SpawnProgression (niveau 1 = Buffle + Zebre seulement).
    # Retours v103 (« plus d'EXPLORATIONS pour passer les etapes ») : explorations PAR NIVEAU relevees a partir du niveau 2
    # (increments x1,5 / x1,6 / x1,8 / x2 aux niveaux 2 / 3 / 4 / 5, niveau 1 des iles 2-5 x1,1, Savane 1 inchange) ;
    # une exploration ne compte qu'a partir d'EXPLORE_MIN m. Tableau avant / apres : IMPL-RETOURS3-EXPLORATIONS.
    "Savane": [
        ("Decouverte", [("EXPL", 2), ("CAPT", 2), ("DISTRUNS", 1, 300)]),
        ("Exploration", [("EXPL", 7), ("SEEN", 4), ("CAPT", 3), ("DISTRUNS", 1, 500), ("HLV", "Buffalo", 2)]),
        ("Aventurier", [("EXPL", 18), ("SEEN", 6), ("CAPT", 5), ("RIDE", 1, 4), ("DISTRUNS", 2, 1000)]),
        ("Expert", [("EXPL", 52), ("SEEN", 9), ("CAPT", 8), ("RIDE", 1, 5), ("DISTRUNS", 4, 1000), ("CLEAN", 5),
                    ("VAR", 1), ("HLV", "Elephant", 3), ("HUP", 8)]),
        ("Maitre de la savane", [("EXPL", 112), ("SEEN", 10), ("CAPT", 9), ("RIDE", 1, 6), ("DISTRUNS", 3, 1500),
                                 ("VAR", 3), ("COINS", 12000), ("HUP", 20), ("BOSS", 1)]),
    ],
    "Jungle": [
        ("Sous la canopee", [("EXPL", 20), ("SEEN", 4), ("CAPT", 3), ("RIDE", 1, 4), ("COINS", 2250), ("HUP", 2)]),
        ("Riviere aux hippopotames", [("EXPL", 53), ("SEEN", 6), ("CAPT", 5), ("RIDE", 1, 5), ("COINS", 6000),
                                      ("DISTRUNS", 4, 1000), ("HLV", "Gorilla", 3), ("HUP", 6)]),
        ("Lianes et marais", [("EXPL", 100), ("SEEN", 10), ("CAPT", 7), ("RIDE", 1, 6), ("COINS", 12000),
                              ("DISTRUNS", 6, 1500), ("SURV", 1, 45), ("HUP", 12)]),
        ("Coeur de la jungle", [("EXPL", 161), ("CAPT", 9), ("SWAPRUNS", 10, 7), ("RIDE", 1, 7), ("COINS", 22500),
                                ("DISTRUNS", 10, 2000), ("CLEAN", 8), ("VAR", 3), ("HLV", "Hippo", 4), ("HUP", 18)]),
        ("L'anaconda ancestrale", [("EXPL", 260), ("SEEN", 10), ("CAPT", 10), ("RIDE", 1, 8), ("COINS", 36000),
                                   ("DISTRUNS", 10, 3000), ("SWAPRUNS", 6, 10), ("VAR", 5), ("HUP", 26), ("BOSS", 1)]),
    ],
    "Montagne": [
        ("Contreforts", [("EXPL", 20), ("SEEN", 4), ("CAPT", 3), ("COINS", 4500), ("HUP", 2)]),
        ("Cols venteux", [("EXPL", 53), ("SEEN", 6), ("CAPT", 5), ("RIDE", 1, 5), ("DISTRUNS", 4, 1500),
                          ("COINS", 13500), ("HLV", "Goat", 3), ("HUP", 6)]),
        ("Glaciers suspendus", [("EXPL", 100), ("SEEN", 8), ("CAPT", 6), ("RIDE", 1, 6), ("DISTRUNS", 6, 2000),
                                ("SURV", 1, 60), ("COINS", 27000), ("HUP", 12)]),
        ("Crete des aigles", [("EXPL", 170), ("CAPT", 8), ("SWAPRUNS", 10, 7), ("DISTRUNS", 10, 2000), ("VAR", 4),
                              ("COINS", 48000), ("HLV", "Yak", 4), ("HUP", 18)]),
        ("L'aigle ancestral", [("EXPL", 260), ("SEEN", 9), ("CAPT", 8), ("RIDE", 1, 7), ("DISTRUNS", 10, 2500),
                               ("VAR", 6), ("COINS", 72000), ("HUP", 26), ("BOSS", 1)]),
    ],
    "Neige": [
        ("Premieres neiges", [("EXPL", 22), ("SEEN", 4), ("CAPT", 4), ("COINS", 15000), ("HUP", 2)]),
        ("La banquise", [("EXPL", 67), ("SEEN", 7), ("CAPT", 6), ("RIDE", 1, 6), ("DISTRUNS", 4, 2000),
                         ("COINS", 36000), ("HLV", "Seal", 3), ("HUP", 7)]),
        ("Aurores", [("EXPL", 121), ("SEEN", 9), ("CAPT", 7), ("RIDE", 1, 7), ("DISTRUNS", 6, 2500),
                     ("SURV", 1, 75), ("COINS", 75000), ("HUP", 13)]),
        ("Blizzard", [("EXPL", 200), ("CAPT", 9), ("SWAPRUNS", 10, 8), ("DISTRUNS", 10, 3000), ("VAR", 5),
                      ("CLEAN", 12), ("COINS", 120000), ("HLV", "Walrus", 5), ("HUP", 20)]),
        ("L'ours polaire ancestral", [("EXPL", 308), ("SEEN", 10), ("CAPT", 9), ("RIDE", 1, 8), ("DISTRUNS", 10, 3500),
                                      ("VAR", 7), ("COINS", 180000), ("HUP", 28), ("BOSS", 1)]),
    ],
    "Antique": [
        ("Les ruines", [("EXPL", 24), ("SEEN", 4), ("CAPT", 4), ("COINS", 21000), ("HUP", 2)]),
        ("La Grande Muraille", [("EXPL", 74), ("SEEN", 7), ("CAPT", 6), ("RIDE", 1, 6), ("DISTRUNS", 4, 2500),
                                ("COINS", 54000), ("HLV", "Horse", 3), ("HUP", 7)]),
        ("Le temple", [("EXPL", 144), ("SEEN", 9), ("CAPT", 8), ("RIDE", 1, 7), ("DISTRUNS", 6, 3000),
                       ("SURV", 1, 90), ("COINS", 105000), ("HUP", 14)]),
        ("Le labyrinthe", [("EXPL", 232), ("CAPT", 9), ("SWAPRUNS", 10, 9), ("DISTRUNS", 10, 3500), ("VAR", 6),
                           ("COINS", 165000), ("HLV", "Tortoise", 5), ("HUP", 22)]),
        ("L'hydre ancestrale", [("EXPL", 358), ("SEEN", 11), ("CAPT", 10), ("RIDE", 1, 8), ("DISTRUNS", 10, 4000),
                                ("VAR", 8), ("COINS", 255000), ("HUP", 30), ("BOSS", 1)]),
    ],
}


# ====================================================================================================================
# OUTILS
# ====================================================================================================================
def fmt(n):
    if isinstance(n, float) and abs(n) < 10 and n != int(n):
        return f"{n:.2f}".rstrip("0").rstrip(".").replace(".", ",")
    return f"{int(round(n)):,}".replace(",", " ")


def table(headers, rows):
    out = ["| " + " | ".join(headers) + " |", "|" + "---|" * len(headers)]
    for r in rows:
        out.append("| " + " | ".join(str(c) for c in r) + " |")
    return "\n".join(out)


def poisson(rng, lam):
    if lam <= 0:
        return 0
    if lam > 30:
        return max(0, int(round(rng.gauss(lam, math.sqrt(lam)))))
    l, k, p = math.exp(-lam), 0, 1.0
    while True:
        p *= rng.random()
        if p <= l:
            return k
        k += 1


def island_rarity_odds(island):
    present = {}
    for _, r, _ in SPECIES[island]:
        present[r] = present.get(r, 0) + 1
    total = sum(SPAWN_WEIGHT[r] for r in present)
    odds = {}
    for name, r, _ in SPECIES[island]:
        odds[name] = SPAWN_WEIGHT[r] / total / present[r]
    return odds


def var_odds(progress, gains=VAR_GAIN):
    w = {t: VAR_BASE[t] * (1 + gains[t] * progress) * VAR_COUNT[t] for t in VAR_TIERS}
    s = sum(w.values())
    return {t: w[t] / s for t in VAR_TIERS}


def crate_value(kind, island, zoo_rate_h=0.0, run_value=0.0):
    m = RUN_MULT[island]
    v = 0.0
    for p, typ, val in CRATES[kind]:
        if typ == "pieces":
            v += p * val * m
        elif typ in DECO_VALUE:
            v += p * DECO_VALUE[typ] * m
        elif typ == "boost_course":
            v += p * BOOST_RUN_VALUE * run_value
        elif typ == "boost_zoo":
            v += p * BOOST_ZOO_VALUE_H * zoo_rate_h
        elif typ == "boost_double":
            v += p * (BOOST_RUN_VALUE * run_value + BOOST_ZOO_VALUE_H * zoo_rate_h)
    return v


def crate_coins(kind, island):
    return sum(p * val for p, typ, val in CRATES[kind] if typ == "pieces") * RUN_MULT[island]


# ====================================================================================================================
# MODELE D'UNE COURSE
# ====================================================================================================================
def run_distance(rng, profile, island):
    p = PROFILES[profile]
    if rng.random() < p["fail"]:
        return rng.uniform(100, 400)
    mu = p["dist"] * DIFFICULTY[island]
    return min(9000.0, rng.gammavariate(3.0, mu / 3.0))


def expected_run(profile, island, dist=None, repeat_share=0.85):
    """Gain moyen (pieces) d'une course, decompose. dist=None : moyenne realiste (courses ratees incluses)."""
    p = PROFILES[profile]
    m = RUN_MULT[island]
    if dist is None:
        mu = p["dist"] * DIFFICULTY[island]
        # moyenne ponderee : courses ratees (250 m) + reussies (mu) ; integrales numeriques simples
        rng = random.Random(SEED)
        samples = [run_distance(rng, profile, island) for _ in range(20000)]
        return _avg_breakdown(samples, profile, island, repeat_share)
    return _avg_breakdown([dist], profile, island, repeat_share)


def crate_factor(d):
    return 1 + (CRATE_FACTOR_MAX - 1) * min(max(d, 0.0), CRATE_RAMP) / CRATE_RAMP


def money_crate_value(d, island):
    """Valeur (pieces, entier) d'une caisse d'argent touchee a d metres de course dans l'ile."""
    return math.floor(CRATE_BASE * RUN_MULT[island] * crate_factor(d) + 1e-6)


def _crate_integral(d):
    """Integrale de crate_factor sur [0, d] (metres equivalents)."""
    if d <= CRATE_RAMP:
        return d + (CRATE_FACTOR_MAX - 1) * d * d / (2 * CRATE_RAMP)
    return CRATE_FACTOR_MAX * d - (CRATE_FACTOR_MAX - 1) * CRATE_RAMP / 2


def crate_income(d, island, collect=CRATE_COLLECT):
    """Pieces de caisses gagnees en moyenne sur une course de d metres (densite nominale x taux de ramassage), sous le garde-fou."""
    raw = CRATES_PER_KM / 1000 * collect * CRATE_BASE * RUN_MULT[island] * _crate_integral(d)
    return min(raw, RUN_CAP_BASE * RUN_MULT[island])


def legacy_income(d, profile, island, repeat_share=0.85):
    """Revenu moyen de course AVANT D11 (distance + pieces ramassees + captures + caisses de piste), sans les missions."""
    p = PROFILES[profile]
    m = RUN_MULT[island]
    odds = island_rarity_odds(island)
    avg_reward = sum(odds[name] * CAPTURE_REWARD[r] for name, r, _ in SPECIES[island])
    dd = min(d, LEGACY_DIST_CAP)
    total = LEGACY_COIN_PER_M * dd * m + LEGACY_TRACK_COINS_PER_KM * d / 1000 * p["pick"] * m
    ncap = 1 + d / p["swap_m"]
    vo = var_odds(min(1.0, d / VAR_RAMP))
    vm = sum(vo[t] * VAR_REWARD[t] for t in VAR_TIERS)
    total += ncap * avg_reward * vm * m * (repeat_share * REPEAT_FACTOR + (1 - repeat_share))
    crates = CRATE_CLASSIC_PER_KM * d / 1000 * p["pick"] * crate_coins("Classique", island)
    crates += math.floor(d / 1500) * crate_coins("Amelioree", island)
    crates += (1 if d >= 3000 else 0) * crate_coins("Rare", island) + (1 if d >= 6000 else 0) * crate_coins("Rare", island)
    return total + crates


def _avg_breakdown(samples, profile, island, repeat_share):
    p = PROFILES[profile]
    m = RUN_MULT[island]
    acc = {"caisses": 0, "missions": 0, "ancien": 0}
    for d in samples:
        acc["caisses"] += crate_income(d, island)
        acc["missions"] += p["missions"] * MISSION_REWARD * m * (0.4 if d < 400 else 1.0)
        acc["ancien"] += legacy_income(d, profile, island, repeat_share)
    n = len(samples)
    out = {k: v / n for k, v in acc.items()}
    out["total"] = out["caisses"] + out["missions"]
    out["distance_m"] = sum(samples) / n
    return out


# ====================================================================================================================
# MODELE DU ZOO
# ====================================================================================================================
def habitat_income(rarity, island, level, var_bonus=0.0):
    return ZOO_BASE_H[rarity] * ZOO_ISLAND[island] * LEVEL_MULT[level - 1] * (1 + min(var_bonus, VAR_ZOO_CAP))


def upgrade_cost(rarity, island, level):
    return int(round(UPGRADE_BASE[rarity] * COST_ISLAND[island] * COST_FACTOR[level] / 10.0) * 10)


def zoo_rate(habitats, services=0.0, decor_points=0, double=False):
    """habitats : liste (rarete, ile, niveau, bonus_variantes). Retourne pieces/h."""
    base = sum(habitat_income(r, i, l, v) for r, i, l, v in habitats)
    mult = 1 + min(services, SERVICES_CAP) + min(decor_points * DECOR_PER_POINT, DECOR_CAP)
    return base * mult * (2 if double else 1)


def offline_gain(rate_h, hours, cap_h=OFFLINE_CAP_H):
    return rate_h * OFFLINE_EFFICIENCY * min(hours, cap_h)


# ====================================================================================================================
# MONTE-CARLO DE PROGRESSION (25 niveaux)
# ====================================================================================================================
class IslandState:
    def __init__(self, island):
        self.island = island
        self.expl = 0  # explorations COMPTEES (course >= EXPLORE_MIN du niveau courant)
        self.played = 0  # courses jouees (temps de jeu), comptees ou non
        self.level = 0  # indice du niveau courant (0 a 4) : seuil d'exploration valide
        self.seen = set()
        self.capt = set()
        self.variants = set()
        self.coins = 0.0
        self.distruns = {}
        self.swapruns = {}
        self.best_ride = 0
        self.best_surv = 0
        self.clean = 0
        self.boss = 0
        self.best_dist = 0
        self.hab_levels = {}  # espece -> niveau (joueur qui suit les objectifs de zoo au plus juste)


def check(level_objs, st):
    for obj in level_objs:
        k = obj[0]
        if k == "EXPL" and st.expl < obj[1]:
            return False
        if k == "SEEN" and len(st.seen) < obj[1]:
            return False
        if k == "CAPT" and len(st.capt) < obj[1]:
            return False
        if k == "RIDE" and st.best_ride < obj[2]:
            return False
        if k == "DISTRUNS" and st.distruns.get(obj[2], 0) < obj[1]:
            return False
        if k == "SWAPRUNS" and st.swapruns.get(obj[2], 0) < obj[1]:
            return False
        if k == "SURV" and st.best_surv < obj[2]:
            return False
        if k == "CLEAN" and st.clean < obj[1]:
            return False
        if k == "VAR" and len(st.variants) < obj[1]:
            return False
        if k == "COINS" and st.coins < obj[1]:
            return False
        if k == "BOSS" and st.boss < 1:
            return False
        if k == "HAB":
            n = sum(1 for lv in st.hab_levels.values() if lv >= obj[2])
            if n < obj[1]:
                return False
        if k == "HUP" and hab_upgrades(st) < obj[1]:
            return False
        if k == "HLV" and hab_level(st, SIM_SPECIES[obj[1]]) < obj[2]:
            return False
    return True


# Especes nommees par les objectifs HLV (identifiant Lua -> nom de la simulation).
SIM_SPECIES = {"Buffalo": "Buffle", "Elephant": "Elephant", "Gorilla": "Gorille", "Hippo": "Hippopotame",
               "Goat": "Chevre", "Yak": "Yak", "Seal": "Phoque", "Walrus": "Morse", "Horse": "Cheval",
               "Tortoise": "Tortue"}


def hab_level(st, name):
    """Niveau de l'habitat d'une espece : 0 tant qu'elle n'est pas capturee, 1 a la capture."""
    if name not in st.capt:
        return 0
    return st.hab_levels.get(name, 1)


def hab_upgrades(st):
    """Somme des ameliorations des habitats de l'ile (objectif HUP / Objectives HabitatUpgrades)."""
    return sum(hab_level(st, n) - 1 for n in st.capt)


def simulate_run(rng, st, profile):
    island = st.island
    p = PROFILES[profile]
    m = RUN_MULT[island]
    d = run_distance(rng, profile, island)
    speed = 40 + 15 * min(1.0, d / 4000)  # m/s moyen (croissance de vitesse)
    duration = d / speed
    odds = island_rarity_odds(island)
    names = [n for n, _, _ in SPECIES[island]]
    weights = [odds[n] for n in names]
    rarity = {n: r for n, r, _ in SPECIES[island]}
    diff = {n: c for n, _, c in SPECIES[island]}
    encounters = poisson(rng, REACH_PER_KM * d / 1000) + 1  # +1 : animal garanti au canon
    pool = rng.choices(names, weights=weights, k=encounters)
    st.seen.update(pool)
    ncap = min(len(pool), 1 + int(d / p["swap_m"]))
    # D11 : l'argent de course vient des caisses d'argent (nombre de caisses touchees ~ Poisson, valeur croissante avec la distance)
    coins = 0.0
    crates_hit = poisson(rng, CRATES_PER_KM / 1000 * CRATE_COLLECT * d)
    for _ in range(crates_hit):
        coins += money_crate_value(rng.uniform(0, d), island)
    coins = min(coins, RUN_CAP_BASE * m)
    rides = set()
    prog = min(1.0, (d + VAR_CARRY * st.best_dist) / VAR_RAMP)
    vo = var_odds(prog)
    for i in range(ncap):
        window = pool[i * 3:(i * 3) + 3] or [rng.choices(names, weights=weights)[0]]
        new = [n for n in window if n not in st.capt]
        target = max(new or window, key=lambda n: RARITIES.index(rarity[n]))
        p_ok = min(0.95, {2: 0.9, 3: 0.8, 4: 0.65, 5: 0.5}[diff[target]] + p["skill"])
        if rng.random() > p_ok:
            target = min(window, key=lambda n: RARITIES.index(rarity[n]))  # repli sur l'animal le plus facile
        tier = rng.choices(VAR_TIERS, weights=[vo[t] for t in VAR_TIERS])[0]
        vid = (target, tier, rng.randrange(VAR_COUNT[tier]))
        st.capt.add(target)  # les captures ne rapportent aucune piece (D11)
        if tier != "Normale":
            st.variants.add(vid)
        rides.add(target)
    missions = poisson(rng, p["missions"] * (0.4 if d < 400 else 1.0))
    coins += missions * MISSION_REWARD * m
    st.played += 1
    counted = d >= EXPLORE_MIN[island][min(st.level, 4)]
    if counted:
        st.expl += 1
    st.coins += coins
    st.best_dist = max(st.best_dist, d)
    st.best_ride = max(st.best_ride, len(rides) + (1 if ncap < len(pool) else 0))
    st.best_surv = max(st.best_surv, duration)
    if counted:
        st.clean += 1  # aucune seconde chance dans la simulation ; une course trop courte ne compte pas
    for thr in (300, 500, 1000, 1500, 2000, 2500, 3000, 3500, 4000):
        if d >= thr:
            st.distruns[thr] = st.distruns.get(thr, 0) + 1
    for k in (7, 8, 9, 10):
        if ncap >= k:
            st.swapruns[k] = st.swapruns.get(k, 0) + 1
    return coins, d


def fulfil_zoo(st, level_objs, wallet=None):
    """Le joueur paie au plus juste les objectifs d'habitats (HLV, HAB, puis HUP par l'amelioration la moins chere).
    wallet (liste [pieces]) : si donne, une amelioration n'est payee que si le solde la couvre (sinon il faut encore
    courir) ; sans wallet, tout est paye aussitot (mesure du cout seul). Retourne le cout depense."""
    spent = 0
    rarity = {n: r for n, r, _ in SPECIES[st.island]}

    def pay(name):
        nonlocal spent
        cur = hab_level(st, name)
        cost = upgrade_cost(rarity[name], st.island, cur + 1)
        if wallet is not None:
            if wallet[0] < cost:
                return False
            wallet[0] -= cost
        st.hab_levels[name] = cur + 1
        spent += cost
        return True

    for obj in level_objs:
        if obj[0] == "HLV":
            name = SIM_SPECIES[obj[1]]
            while name in st.capt and hab_level(st, name) < obj[2]:
                if not pay(name):
                    return spent
    for obj in level_objs:
        if obj[0] != "HAB":
            continue
        need, lvl = obj[1], obj[2]
        owned = sorted(st.capt, key=lambda n: RARITIES.index(rarity[n]))
        for name in owned[:need]:
            while hab_level(st, name) < lvl:
                if not pay(name):
                    return spent
    for obj in level_objs:
        if obj[0] != "HUP":
            continue
        while hab_upgrades(st) < obj[1]:
            options = [n for n in st.capt if hab_level(st, n) < 9]
            if not options:
                break
            name = min(options, key=lambda n: upgrade_cost(rarity[n], st.island, hab_level(st, n) + 1))
            if not pay(name):
                return spent
    return spent


ZONE_COST = {"Jungle": 4000, "Montagne": 10000, "Neige": 16000, "Antique": 24000}  # Hub.Zones (prix des zones du bateau)


def progression_mc(players=MC_PLAYERS, profile_override=None, with_counted=False, wallet=False):
    """Monte-Carlo des 25 niveaux. wallet=True : les ameliorations d'habitats et les zones se paient avec les pieces
    reellement gagnees (courses + recompenses de niveau ; le revenu du zoo est ignore, ce qui couvre les autres depenses
    du joueur) ; s'il manque des pieces, le joueur court encore (zone : sur l'ile precedente). wallet=False : tout est
    paye aussitot (rythme des objectifs seuls)."""
    rng = random.Random(SEED)
    results = {isl: [[] for _ in range(5)] for isl in ISLANDS}  # courses JOUEES par niveau (temps de jeu)
    counted = {isl: [[] for _ in range(5)] for isl in ISLANDS}  # dont explorations comptees
    coins_lv = {isl: [[] for _ in range(5)] for isl in ISLANDS}
    zoo_spent = {isl: [] for isl in ISLANDS}
    for _ in range(players):
        purse = [0.0] if wallet else None
        prev = None
        for island in ISLANDS:
            profile = profile_override or MAIN_PATH[island]
            st = IslandState(island)
            spent = 0
            extra_zone_runs = 0
            if wallet and island in ZONE_COST:
                while purse[0] < ZONE_COST[island] and prev is not None:
                    c, _ = simulate_run(rng, prev[0], prev[1])
                    purse[0] += c
                    extra_zone_runs += 1
                purse[0] -= ZONE_COST[island]
            for li, (name, objs) in enumerate(LEVELS[island]):
                st.level = li
                runs_before = st.played - (extra_zone_runs if li == 0 else 0)
                expl_before = st.expl
                coins_before = st.coins
                guard = 0
                while True:
                    spent += fulfil_zoo(st, objs, purse)
                    non_boss = [o for o in objs if o[0] != "BOSS"]
                    if check(non_boss, st):
                        if any(o[0] == "BOSS" for o in objs) and st.boss < 1:
                            # tentative de boss = une exploration
                            st.expl += 1
                            st.played += 1
                            if rng.random() < PROFILES[profile]["boss"]:
                                st.boss = 1
                            continue
                        break
                    c, _ = simulate_run(rng, st, profile)
                    if purse is not None:
                        purse[0] += c
                    guard += 1
                    if guard > 2000:
                        break
                if purse is not None:
                    purse[0] += level_reward(island, li)
                results[island][li].append(st.played - runs_before)
                counted[island][li].append(st.expl - expl_before)
                coins_lv[island][li].append(st.coins - coins_before)
            zoo_spent[island].append(spent)
            prev = (st, profile)
    if with_counted:
        return results, coins_lv, zoo_spent, counted
    return results, coins_lv, zoo_spent


def pct(values, q):
    s = sorted(values)
    return s[min(len(s) - 1, int(q * len(s)))]


# ====================================================================================================================
# SECTIONS D'AFFICHAGE
# ====================================================================================================================
def section_constants():
    print("## Constantes principales\n")
    rows = [[i, DEX_OF[i], fmt(RUN_MULT[i]), fmt(ZOO_ISLAND[i]), fmt(COST_ISLAND[i]), fmt(DIFFICULTY[i]),
             LEVEL_CAP[i], SECOND_CHANCE_COST[i]] for i in ISLANDS]
    print(table(["Ile", "Region du Dex", "Mult. course", "Mult. zoo", "Mult. cout", "Distance relative",
                 "Niveau max d'habitat", "Seconde chance"], rows))
    print()


def section_secondchance():
    print("## Seconde chance en pieces (1 par course, comptee dans les 3 revives)\n")
    print("Cout rapporte au gain moyen d'une course du joueur du chemin principal et au revenu horaire de son zoo.\n")
    rows = []
    for island in ISLANDS:
        run = expected_run(MAIN_PATH[island], island)["total"]
        zoo_h = ZOO_SNAPSHOT_RATE(island)
        for label, table_ in (("proposition", SECOND_CHANCE_PROPOSED), ("retenu", SECOND_CHANCE_COST)):
            c = table_[island]
            rows.append([island, label, fmt(c), fmt(run), f"{c / run:.1f}".replace(".", ","), fmt(zoo_h),
                         f"{60 * c / zoo_h:.0f} min".replace(".", ",")])
    print(table(["Ile", "Valeur", "Cout", "Gain moyen d'une course", "Cout en courses", "Zoo (pieces/h)",
                 "Cout en minutes de zoo"], rows))
    print()


def section_runs():
    print("## Economie de course\n")
    print("### Gain moyen realiste d'une course (courses ratees incluses), par ile et par profil\n")
    rows = []
    for island in ISLANDS:
        row = [island]
        for prof in PROFILES:
            e = expected_run(prof, island)
            row.append(f"{fmt(e['total'])} ({fmt(e['distance_m'])} m)")
        rows.append(row)
    print(table(["Ile", "Debutant", "Intermediaire", "Avance"], rows))
    print()
    print("### Decomposition (joueur du chemin principal sur chaque ile) : caisses d'argent contre revenu d'avant D11\n")
    rows = []
    for island in ISLANDS:
        e = expected_run(MAIN_PATH[island], island)
        rows.append([island, MAIN_PATH[island], fmt(e["distance_m"]), fmt(e["ancien"]), fmt(e["caisses"]),
                     f"{100 * (e['caisses'] / e['ancien'] - 1):+.1f} %".replace(".", ","), fmt(e["missions"]),
                     fmt(e["total"])])
    print(table(["Ile", "Profil", "Distance moy. (m)", "Revenu d'avant D11 (hors missions)", "Caisses d'argent",
                 "Ecart", "Missions en partie", "Total"], rows))
    print()
    print("### Ecart caisses / ancien revenu, tous les profils\n")
    rows = []
    for island in ISLANDS:
        row = [island]
        for prof in PROFILES:
            e = expected_run(prof, island)
            row.append(f"{fmt(e['caisses'])} contre {fmt(e['ancien'])} ({100 * (e['caisses'] / e['ancien'] - 1):+.0f} %)")
        rows.append(row)
    print(table(["Ile", "Debutant", "Intermediaire", "Avance"], rows))
    print()
    print("### Valeur d'une caisse selon la distance de course (pieces, par ile)\n")
    rows = []
    for d in (0, 500, 1000, 1500, 3000):
        rows.append([f"{d} m"] + [fmt(money_crate_value(d, island)) for island in ISLANDS])
    print(table(["Distance de course"] + ISLANDS, rows))
    print()
    print("### Course courte / moyenne / longue (intermediaire)\n")
    rows = []
    for island in ISLANDS:
        row = [island]
        for d in (500, 1500, 3000, 5000):
            row.append(fmt(expected_run("Intermediaire", island, dist=d)["total"]))
        rows.append(row)
    print(table(["Ile", "Courte 500 m", "Moyenne 1 500 m", "Longue 3 000 m", "Tres longue 5 000 m"], rows))
    print()
    print("### Revenu actif sur 10 courses, 30 min, 1 h (10 courses = 30 min)\n")
    rows = []
    for prof in PROFILES:
        for island in ISLANDS:
            e = expected_run(prof, island)["total"]
            rows.append([prof, island, fmt(e), fmt(10 * e), fmt(10 * e), fmt(RUNS_PER_HOUR * e)])
    print(table(["Profil", "Ile", "1 course", "10 courses", "30 min", "1 h"], rows))
    print()


def section_crates():
    print("## Caisses : valeur moyenne en pieces equivalentes (joueur du chemin principal)\n")
    rows = []
    for kind in CRATES:
        row = [kind]
        for island in ISLANDS:
            run_v = expected_run(MAIN_PATH[island], island)["total"]
            row.append(fmt(crate_value(kind, island, zoo_rate_h=ZOO_SNAPSHOT_RATE(island), run_value=run_v)))
        rows.append(row)
    print(table(["Caisse"] + ISLANDS, rows))
    print()
    print("Pieces seules (moyenne) : " + ", ".join(
        f"{k} {fmt(crate_coins(k, 'Savane'))} x mult. d'ile" for k in CRATES))
    print()


def snapshot_zoo(island):
    """Zoo type d'un joueur du chemin principal qui ARRIVE au niveau 3 de l'ile donnee."""
    habitats = []
    idx = ISLANDS.index(island)
    for j, isl in enumerate(ISLANDS[:idx + 1]):
        for name, r, _ in SPECIES[isl]:
            if r == "Legendaire":
                continue
            if j == idx and r in ("Rare", "Epique"):
                continue  # ile en cours : rares pas encore capturees
            lvl = int(min(LEVEL_CAP[ISLANDS[idx]] - 1, 2 + (idx - j) * 1.5))
            if r in ("Rare", "Epique"):
                lvl -= 1
            lvl = max(1, lvl)
            if idx == 0:
                lvl = 2 if r == "Commun" else 1
            habitats.append((r, isl, lvl, 0.06 * (idx - j + 1)))
    services = [0.0, 0.05, 0.13, 0.21, 0.27][idx]
    decor = [4, 12, 25, 40, 55][idx]
    return habitats, services, decor


def ZOO_SNAPSHOT_RATE(island):
    h, s, d = snapshot_zoo(island)
    return zoo_rate(h, s, d)


def section_zoo():
    print("## Zoo : revenu horaire par habitat (pieces/h, sans variantes ni services)\n")
    for island in ISLANDS:
        rows = []
        for r in RARITIES:
            if not any(rr == r for _, rr, _ in SPECIES[island]):
                continue
            rows.append([r] + [fmt(habitat_income(r, island, lv)) for lv in range(1, 10)])
        print(f"### {island} (mult. zoo {fmt(ZOO_ISLAND[island])})\n")
        print(table(["Rarete"] + [f"Niv {lv}" for lv in range(1, 10)], rows))
        print()
    print("## Cout d'amelioration d'un habitat (pieces pour ATTEINDRE le niveau)\n")
    for island in ISLANDS:
        rows = []
        for r in RARITIES:
            if not any(rr == r for _, rr, _ in SPECIES[island]):
                continue
            costs = [upgrade_cost(r, island, lv) for lv in range(2, 10)]
            rows.append([r] + [fmt(c) for c in costs] + [fmt(sum(costs[:LEVEL_CAP[island] - 1]))])
        print(f"### {island}\n")
        print(table(["Rarete"] + [f"-> {lv}" for lv in range(2, 10)] + [f"Total jusqu'au plafond ({LEVEL_CAP[island]})"],
                    rows))
        print()
    print("## Amortissement par le seul revenu du zoo (heures) : cout / gain horaire du niveau\n")
    rows = []
    for r in ("Commun", "Rare", "Epique"):
        row = [f"{r} (Savane)"]
        for lv in range(2, 10):
            gain = habitat_income(r, "Savane", lv) - habitat_income(r, "Savane", lv - 1)
            row.append(fmt(upgrade_cost(r, "Savane", lv) / gain))
        rows.append(row)
    print(table(["Habitat"] + [f"-> {lv}" for lv in range(2, 10)], rows))
    print()
    print("## Zoo type d'un joueur du chemin principal (a l'arrivee au niveau 3 de l'ile)\n")
    rows = []
    for island in ISLANDS:
        h, s, d = snapshot_zoo(island)
        rate = zoo_rate(h, s, d)
        rows.append([island, len(h), fmt(sum(lv for _, _, lv, _ in h) / len(h)), f"+{int(s * 100)} %",
                     f"+{d * DECOR_PER_POINT * 100:.1f} %".replace(".", ","), fmt(rate), fmt(rate / 60)])
    print(table(["Ile", "Habitats", "Niveau moyen", "Services", "Decor", "Pieces/h", "Pieces/min"], rows))
    print()


def section_offline():
    print("## Hors ligne (plafond 4 h ; 5 h puis 6 h avec le coffre du zoo)\n")
    rows = []
    for island in ISLANDS:
        rate = ZOO_SNAPSHOT_RATE(island)
        row = [island, fmt(rate)]
        for hrs in (1, 2, 4, 8, 24, 72):
            row.append(fmt(offline_gain(rate, hrs)))
        row.append(fmt(offline_gain(rate, 24, 6)))
        rows.append(row)
    print(table(["Zoo (ile)", "Pieces/h", "1 h", "2 h", "4 h", "8 h", "24 h", "72 h", "24 h coffre 6 h"], rows))
    print()


def section_balance():
    print("## Zoo et courses : comparaison et rapport actif / passif\n")
    rows = []
    for island in ISLANDS:
        prof = MAIN_PATH[island]
        run = expected_run(prof, island)["total"]
        rate = ZOO_SNAPSHOT_RATE(island)
        active_h = RUNS_PER_HOUR * run
        share = rate / (rate + active_h)
        rows.append([island, prof, fmt(run), fmt(10 * run), fmt(active_h), fmt(rate), fmt(4 * rate), fmt(8 * rate),
                     fmt(offline_gain(rate, 99)), f"{100 * share:.0f} %",
                     fmt(offline_gain(rate, 99) / run)])
    print(table(["Ile", "Profil", "1 course", "30 min", "1 h courses", "Zoo /h", "Zoo 4 h", "Zoo 8 h (en ligne)",
                 "Hors ligne au plafond", "Part passive en jeu", "Plafond = N courses"], rows))
    print()


def section_rarity():
    print("## Probabilites de rencontre par espece (par ile)\n")
    for island in ISLANDS:
        odds = island_rarity_odds(island)
        rows = [[n, r, f"{100 * odds[n]:.1f} %".replace(".", ","), c, fmt(CAPTURE_REWARD[r] * RUN_MULT[island]),
                 fmt(habitat_income(r, island, 1))] for n, r, c in SPECIES[island]]
        print(f"### {island}\n")
        print(table(["Espece", "Rarete", "Rencontre", "Difficulte (1-5)", "Capture (pieces)", "Zoo niv 1 (/h)"], rows))
        print()
    print("## Variantes : probabilite par palier (une capture)\n")
    rows = []
    for prog, label in ((0, "debut de course"), (0.5, "3 000 m"), (1, ">= 6 000 m")):
        old = var_odds(prog, VAR_GAIN_OLD)
        new = var_odds(prog)
        rows.append([label] + [f"{100 * old[t]:.1f} % -> {100 * new[t]:.1f} %".replace(".", ",") for t in VAR_TIERS])
    print(table(["Progression", "Normale", "Insolite (x2)", "Rare (x3)", "Precieuse (x2)", "Mythique (x1)"], rows))
    print()


def section_levels():
    res, coins, zs, cnt = progression_mc(with_counted=True)
    print(f"## Monte-Carlo de progression ({MC_PLAYERS} joueurs, graine {SEED}, 1 course = 3 min)\n")
    print("Courses = courses jouees (temps de jeu) ; explorations = courses comptees (>= EXPLORE_MIN du niveau).\n")
    rows = []
    cum = 0.0
    for island in ISLANDS:
        tot_isl = 0.0
        for li in range(5):
            runs = res[island][li]
            med = sum(runs) / len(runs)
            tot_isl += med
            cum += med
            expl = dict(LEVELS[island][li][1] and [(o[0], o[1]) for o in LEVELS[island][li][1]]).get("EXPL", 0)
            rows.append([f"{island} {li + 1}", LEVELS[island][li][0], expl, EXPLORE_MIN[island][li], fmt(med),
                         fmt(sum(cnt[island][li]) / len(runs)), fmt(pct(runs, 0.9)),
                         fmt(med * RUN_CYCLE_MIN), fmt(sum(coins[island][li]) / len(runs)), fmt(cum * RUN_CYCLE_MIN / 60)])
        rows.append([f"**{island}**", "total ile", "", "", fmt(tot_isl), "", "", fmt(tot_isl * RUN_CYCLE_MIN), "",
                     f"zoo obligatoire : {fmt(sum(zs[island]) / len(zs[island]))} pieces"])
    print(table(["Niveau", "Nom", "Cible explorations (cumul)", "Seuil (m)", "Courses (moy.)", "dont comptees",
                 "90e centile", "Minutes", "Pieces de course gagnees", "Heures cumulees"], rows))
    print()
    return res


def section_habitats():
    """Habitats et passages de niveau (IMPL-HABITATS-NIVEAUX) : courbe de cout avant/apres, objectifs d'habitat, et goulot
    d'argent : courses jouees quand les ameliorations et les zones se paient avec les pieces gagnees (wallet) par rapport
    au rythme des objectifs seuls. Code retour 1 si un niveau bloque, si le goulot d'une ile depasse 15 % de sa duree ou si
    la duree totale sort de 70-90 h."""
    print("## Habitats : cout pour monter un habitat de 1 a 9 (Savane), avant -> apres\n")
    rows = []
    for r in ("Commun", "Peu commun", "Rare", "Epique"):
        old = [int(round(UPGRADE_BASE[r] * COST_FACTOR_OLD[lv] / 10.0) * 10) for lv in range(2, 10)]
        new = [upgrade_cost(r, "Savane", lv) for lv in range(2, 10)]
        rows.append([r] + [fmt(c) for c in new] + [f"{fmt(sum(old))} -> {fmt(sum(new))}"])
    print(table(["Classe"] + [f"-> {lv}" for lv in range(2, 10)] + ["Total 1 -> 9"], rows))
    print()
    base, _, spent_free, cnt = progression_mc(with_counted=True)
    paid, _, spent_paid = progression_mc(wallet=True)
    print("## Objectifs d'habitat par niveau et goulot d'argent (moyennes Monte-Carlo, 1 course = 3 min)\n")
    rows, ok = [], True
    tot_free = tot_paid = 0.0
    for island in ISLANDS:
        isl_free = isl_paid = 0.0
        for li in range(5):
            f = sum(base[island][li]) / len(base[island][li])
            w = sum(paid[island][li]) / len(paid[island][li])
            isl_free += f
            isl_paid += w
            if max(paid[island][li]) > 2000:
                ok = False
            habs = [o for o in LEVELS[island][li][1] if o[0] in ("HUP", "HLV", "HAB")]
            label = ", ".join(f"{o[1]} amel." if o[0] == "HUP" else (f"{o[1]} niv. {o[2]}" if o[0] == "HLV"
                              else f"{o[1]} hab. niv. {o[2]}") for o in habs) or "-"
            rows.append([f"{island} {li + 1}", label, fmt(f), fmt(w), f"{100 * (w - f) / f:+.0f} %"])
        share = (isl_paid - isl_free) / isl_free
        if share > 0.15:
            ok = False
        tot_free += isl_free
        tot_paid += isl_paid
        rows.append([f"**{island}**", f"zoo obligatoire {fmt(sum(spent_paid[island]) / len(spent_paid[island]))} p.",
                     fmt(isl_free), fmt(isl_paid), f"{100 * share:+.1f} %"])
    h_free, h_paid = tot_free * RUN_CYCLE_MIN / 60, tot_paid * RUN_CYCLE_MIN / 60
    rows.append(["**Total**", "", f"{fmt(tot_free)} ({h_free:.1f} h)".replace(".", ","),
                 f"{fmt(tot_paid)} ({h_paid:.1f} h)".replace(".", ","), f"{100 * (tot_paid - tot_free) / tot_free:+.1f} %"])
    print(table(["Niveau", "Objectifs d'habitat", "Courses (objectifs seuls)", "Courses (paye avec ses pieces)",
                 "Goulot"], rows))
    print()
    if not (70 <= h_paid <= 90):
        ok = False
    print("habitats : OK" if ok else "habitats : HORS BORNES")
    if not ok:
        sys.exit(1)


def level_reward(island, li):
    return int(LEVEL_REWARD[li] * RUN_MULT[island])


# ---------------------------------------------------------------- SIMULATIONS ----------------------------------------
def sim_beginner():
    print("### Simulation 1 : debutant (Savane)\n")
    rng = random.Random(SEED + 1)
    st = IslandState("Savane")
    coins, log, first_buy, lvl = 0.0, [], None, 0
    zoo_h = [("Commun", "Savane", 1, 0.0)]  # habitat du Buffle (monture de depart)
    minutes = 0
    for k in range(1, 81):
        st.level = min(lvl, 4)
        gain, d = simulate_run(rng, st, "Debutant")
        minutes += RUN_CYCLE_MIN
        zoo_h = [("Commun" if n in ("Buffle", "Zebre") else
                  {"Girafe": "Peu commun", "Autruche": "Peu commun", "Hyene": "Peu commun"}.get(n, "Rare"),
                  "Savane", 1, 0.0) for n in st.capt | {"Buffle"}]
        zoo = zoo_rate(zoo_h) * RUN_CYCLE_MIN / 60
        coins += gain + zoo
        while lvl < 5 and check(LEVELS["Savane"][lvl][1] if lvl < 4 else
                                [o for o in LEVELS["Savane"][lvl][1] if o[0] != "BOSS"], st):
            if LEVELS["Savane"][lvl][1][-1][0] == "BOSS" and st.boss < 1:
                st.boss = 1  # tentative reussie supposee (voir Monte-Carlo pour les echecs)
            coins += level_reward("Savane", lvl)
            log.append((k, minutes, f"niveau {lvl + 1} valide (+{level_reward('Savane', lvl)})"))
            lvl += 1
            if lvl == 2:
                fulfil_zoo(st, LEVELS["Savane"][1][1])
        if first_buy is None and coins >= upgrade_cost("Commun", "Savane", 2):
            first_buy = (k, minutes, coins)
        if k in (3, 10):
            log.append((k, minutes, f"solde {fmt(coins)} pieces, {len(st.capt)} especes capturees, "
                                    f"{len(st.seen)} decouvertes"))
        if lvl >= 5:
            break
    for k, mnt, msg in log:
        print(f"- course {k} ({fmt(mnt)} min) : {msg}")
    print(f"- premier achat possible (habitat Commun -> niveau 2, {upgrade_cost('Commun', 'Savane', 2)} pieces) : "
          f"course {first_buy[0]} ({fmt(first_buy[1])} min)")
    print(f"- service Snacks niveau 1 (500 pieces) : environ {fmt(500 / expected_run('Debutant', 'Savane')['total'])} "
          f"courses de debutant")
    print()


def sim_intermediate():
    print("### Simulation 2 : intermediaire (Jungle, zoo developpe)\n")
    run = expected_run("Intermediaire", "Jungle")
    h, s, d = snapshot_zoo("Jungle")
    rate = zoo_rate(h, s, d)
    print(f"- course moyenne Jungle : {fmt(run['total'])} pieces ({fmt(run['distance_m'])} m) ; 1 h de courses : "
          f"{fmt(RUNS_PER_HOUR * run['total'])}")
    print(f"- zoo : {len(h)} habitats, {fmt(rate)} pieces/h ; en session d'1 h : actif "
          f"{fmt(RUNS_PER_HOUR * run['total'])} + passif {fmt(rate)} = part passive "
          f"{100 * rate / (rate + RUNS_PER_HOUR * run['total']):.0f} %")
    nxt = [("Habitat Commun Jungle -> 4", upgrade_cost("Commun", "Jungle", 4)),
           ("Habitat Rare Jungle -> 3", upgrade_cost("Rare", "Jungle", 3)),
           ("Habitat Commun Savane -> 5", upgrade_cost("Commun", "Savane", 5)),
           ("Service Souvenirs niv 1", 900), ("Service Snacks niv 2", 1500)]
    for label, c in nxt:
        print(f"- prochain achat : {label} = {fmt(c)} pieces = {fmt(c / run['total'])} courses")
    print()


def sim_advanced():
    print("### Simulation 3 : avance (Antique, plusieurs iles, animaux rares)\n")
    run = expected_run("Avance", "Antique")
    h, s, d = snapshot_zoo("Antique")
    rate = zoo_rate(h, s, d)
    print(f"- course moyenne Antique : {fmt(run['total'])} pieces ; 1 h : {fmt(RUNS_PER_HOUR * run['total'])} ; "
          f"zoo {len(h)} habitats {fmt(rate)}/h (part passive "
          f"{100 * rate / (rate + RUNS_PER_HOUR * run['total']):.0f} %)")
    for island in ("Savane", "Jungle"):
        e = expected_run("Avance", island)
        print(f"- interet des anciennes iles : course {island} = {fmt(e['total'])} pieces "
              f"({100 * e['total'] / run['total']:.0f} % de l'Antique) mais variantes Mythiques et habitats a completer")
    full = 0
    for isl in ISLANDS:
        for _, r, _ in SPECIES[isl]:
            full += sum(upgrade_cost(r, isl, lv) for lv in range(2, 10))
    print(f"- tous les habitats des 5 iles au niveau 9 : {fmt(full)} pieces = {fmt(full / (RUNS_PER_HOUR * run['total'] + rate))} h "
          f"de jeu avance (objectif d'apres-jeu)")
    p_leg = island_rarity_odds("Antique")["Hydre"]
    print(f"- espece Legendaire (Hydre) : {100 * p_leg:.1f} % des rencontres ; chance de capturer UNE variante "
          f"Mythique d'une espece donnee par capture : {fmt(100 * var_odds(1)['Mythique'])} %")
    print()


def sim_absent():
    print("### Simulation 4 : absent plusieurs heures (zoo de la Jungle)\n")
    rate = ZOO_SNAPSHOT_RATE("Jungle")
    rows = []
    for hrs in (0.5, 1, 2, 3, 4, 6, 12, 48):
        got = offline_gain(rate, hrs)
        rows.append([fmt(hrs), fmt(rate * OFFLINE_EFFICIENCY * hrs), fmt(got), "oui" if hrs >= OFFLINE_CAP_H else "non",
                     fmt(max(0, rate * OFFLINE_EFFICIENCY * hrs - got))])
    print(table(["Absence (h)", "Genere hors ligne (50 %) sans plafond", "Recupere", "Plafond atteint", "Perdu"], rows))
    print(f"\nPlafond atteint au bout de {OFFLINE_CAP_H} h ; message de retour : temps d'absence, pieces generees, "
          f"plafond atteint ou non, montant recupere.\n")


def sim_zoo_only():
    print("### Simulation 5 : zoo seulement (le joueur arrete les courses apres le niveau 2 de la Savane)\n")
    hab = [("Commun", "Savane", 1, 0.0), ("Commun", "Savane", 1, 0.0), ("Peu commun", "Savane", 1, 0.0),
           ("Peu commun", "Savane", 1, 0.0), ("Rare", "Savane", 1, 0.0)]
    coins, services = 600.0, 0.0
    days = []
    for day in range(1, 15):
        for _ in range(3):  # 3 connexions par jour, chacune apres >= 4 h
            coins += offline_gain(zoo_rate(hab, services), 8)
            # achats : habitats jusqu'au plafond Savane (3), puis services Savane
            changed = True
            while changed:
                changed = False
                for i, (r, isl, lv, vb) in enumerate(hab):
                    if lv < LEVEL_CAP["Savane"] and coins >= upgrade_cost(r, isl, lv + 1):
                        coins -= upgrade_cost(r, isl, lv + 1)
                        hab[i] = (r, isl, lv + 1, vb)
                        changed = True
            if services < 0.14 and coins >= 4000:
                coins -= 4000
                services = min(0.14, services + 0.07)
        if day in (1, 3, 7, 14):
            days.append([day, fmt(zoo_rate(hab, services)), fmt(coins), max(lv for _, _, lv, _ in hab), "2 / 25"])
    print(table(["Jour", "Zoo /h", "Pieces en banque", "Niveau max d'habitat", "Niveaux valides"], days))
    print("\nLe zoo plafonne (habitats bloques au niveau 3 tant que la Savane n'est pas finie, aucune nouvelle espece) : "
          "les pieces s'accumulent sans debloquer de niveau. Il faut des explorations pour progresser.\n")


def sim_runs_only():
    print("### Simulation 6 : courses seulement (aucun achat de zoo hors objectifs, caisse du zoo jamais encaissee)\n")
    res, coins, zs = progression_mc(players=200)
    total_runs = 0
    total_coins = 0
    for island in ISLANDS:
        total_runs += sum(sum(res[island][li]) / len(res[island][li]) for li in range(5))
        total_coins += sum(sum(coins[island][li]) / len(coins[island][li]) for li in range(5))
    zoo_mand = sum(sum(zs[i]) / len(zs[i]) for i in ISLANDS)
    lvl_rewards = sum(level_reward(i, li) for i in ISLANDS for li in range(5))
    print(f"- 25 niveaux en {fmt(total_runs)} courses jouees ({fmt(total_runs * RUN_CYCLE_MIN / 60)} h)")
    print(f"- pieces de course gagnees : {fmt(total_coins)} + recompenses de niveaux {fmt(lvl_rewards)}")
    print(f"- depenses obligatoires de zoo (objectifs HAB) : {fmt(zoo_mand)} pieces "
          f"({fmt(100 * zoo_mand / (total_coins + lvl_rewards))} % des gains)")
    print("- conclusion : la progression ne demande pas de developper le zoo ; les objectifs de zoo coutent moins de "
          "2 courses chacun.\n")


def section_sims():
    print("## Simulations obligatoires\n")
    sim_beginner()
    sim_intermediate()
    sim_advanced()
    sim_absent()
    sim_zoo_only()
    sim_runs_only()


def section_global():
    print("## Tableau de balancing global (par ile)\n")
    res, coins, zs = progression_mc(players=200)
    rows = []
    for island in ISLANDS:
        prof = MAIN_PATH[island]
        run = expected_run(prof, island)
        runs = sum(sum(res[island][li]) / len(res[island][li]) for li in range(5))
        rate = ZOO_SNAPSHOT_RATE(island)
        rarest = max(SPECIES[island], key=lambda s: RARITIES.index(s[1]))
        caps = sum(upgrade_cost(r, island, lv) for _, r, _ in SPECIES[island] for lv in range(2, LEVEL_CAP[island] + 1))
        rows.append([island, len(SPECIES[island]), fmt(runs), fmt(runs * RUN_CYCLE_MIN / 60),
                     fmt(sum(level_reward(island, li) for li in range(5))), fmt(run["total"]), fmt(run["caisses"]),
                     fmt(rate), fmt(offline_gain(rate, 99)), fmt(caps), f"{rarest[0]} ({rarest[1]})",
                     fmt(3 * DAILY_REWARD * RUN_MULT[island]), fmt(5 * WEEKLY_REWARD * RUN_MULT[island])])
    print(table(["Ile", "Especes", "Explorations", "Heures", "Recompenses niveaux", "Course moy.", "dont caisses d'argent",
                 "Zoo /h", "Hors ligne max", "Habitats de l'ile au plafond", "Plus rare", "Quotidiennes /j",
                 "Hebdo /sem"], rows))
    print()


# ---------------------------------------------------------------- SYNCHRO AVEC LE CODE (lot 4) -----------------------
LUA_ISLAND = {"Savane": "Savanna", "Jungle": "Jungle", "Montagne": "Glacier", "Neige": "Polar", "Antique": "Antique"}


def _lua_obj(o):
    k = o[0]
    forms = {
        "EXPL": lambda: f'{{ Kind = "Explorations", Target = {o[1]} }}',
        "SEEN": lambda: f'{{ Kind = "SpeciesDiscovered", Target = {o[1]} }}',
        "CAPT": lambda: f'{{ Kind = "SpeciesCaptured", Target = {o[1]} }}',
        "RIDE": lambda: f'{{ Kind = "RunDistinctAnimals", Min = {o[2]}, Target = 1 }}',
        "DISTRUNS": lambda: f'{{ Kind = "RunDistance", Min = {o[2]}, Target = {o[1]} }}',
        "SWAPRUNS": lambda: f'{{ Kind = "RunSwaps", Min = {o[2]}, Target = {o[1]} }}',
        "SURV": lambda: f'{{ Kind = "RunSurvival", Min = {o[2]}, Target = 1 }}',
        "CLEAN": lambda: f'{{ Kind = "CleanRuns", Target = {o[1]} }}',
        "VAR": lambda: f'{{ Kind = "VariantsDiscovered", Target = {o[1]} }}',
        "COINS": lambda: f'{{ Kind = "CoinsEarned", Target = {o[1]} }}',
        "HAB": lambda: f'{{ Kind = "HabitatsAtLevel", Min = {o[2]}, Target = {o[1]} }}',
        "HUP": lambda: f'{{ Kind = "HabitatUpgrades", Target = {o[1]} }}',
        "HLV": lambda: f'{{ Kind = "HabitatLevel", Species = "{o[1]}", Target = {o[2]} }}',
        "BOSS": lambda: '{ Kind = "BossDefeated", Target = 1 }',
    }
    return forms[k]()


def lua_levels_block():
    out = ["local V2_OBJECTIVES = {"]
    for s in ("Savane", "Jungle", "Montagne", "Neige", "Antique"):
        out.append(f"\t{LUA_ISLAND[s]} = {{")
        for _name, objs in LEVELS[s]:
            out.append("\t\t{")
            out.extend("\t\t\t" + _lua_obj(o) + "," for o in objs)
            out.append("\t\t},")
        out.append("\t},")
    out.append("}")
    # seuils d'exploration valide (m) par ile et par niveau (retours v103)
    out.append("local EXPLORE_MIN = {")
    for s in ("Savane", "Jungle", "Montagne", "Neige", "Antique"):
        out.append(f"\t{LUA_ISLAND[s]} = {{ " + ", ".join(str(v) for v in EXPLORE_MIN[s]) + " },")
    out.append("}")
    return "\n".join(out) + "\n"


def section_luasync():
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "ReplicatedStorage", "WildRush",
                        "ProgressionTables.lua")
    text = open(path, encoding="utf-8").read()
    a, b = text.index("-- BEGIN V2 DATA\n") + len("-- BEGIN V2 DATA\n"), text.index("-- END V2 DATA")
    block = lua_levels_block()
    if "--write" in sys.argv:
        open(path, "w", encoding="utf-8").write(text[:a] + block + text[b:])
        print("bloc V2 reecrit")
        return
    if text[a:b] == block:
        print("luasync : OK (ProgressionTables.lua = economy_sim.LEVELS)")
    else:
        print("luasync : ECART entre ProgressionTables.lua et economy_sim.LEVELS (relancer avec --write)")
        sys.exit(1)
    # courbe de cout des habitats : ZooIncome.COST_FACTOR doit etre la copie exacte de COST_FACTOR (IMPL-HABITATS-NIVEAUX)
    import re
    zi = open(os.path.join(os.path.dirname(path), "ZooIncome.lua"), encoding="utf-8").read()
    m = re.search(r"ZooIncome\.COST_FACTOR\s*=\s*\{([^}]*)\}", zi)
    lua_cf = {int(k): float(v) for k, v in re.findall(r"\[(\d+)\]\s*=\s*([\d.]+)", m.group(1))} if m else {}
    if lua_cf == {k: float(v) for k, v in COST_FACTOR.items()}:
        print("luasync : OK (ZooIncome.COST_FACTOR = economy_sim.COST_FACTOR)")
    else:
        print("luasync : ECART entre ZooIncome.COST_FACTOR et economy_sim.COST_FACTOR")
        sys.exit(1)


def _lua_list(text, name):
    import re
    m = re.search(name.replace(".", r"\.") + r"\s*=\s*\{([^}]*)\}", text)
    return [int(x) for x in m.group(1).split(",") if x.strip()]


def section_retention():
    """Retention (Jeu-2-Rodeo-IMPL-RETENTION.md) : coffre gratuit et bonus de l'animal de la semaine, lus dans Retention.lua.
    Code retour 1 si un montant sort des bornes : coffre entre 1/3 et 1/2 d'une course de debutant, bonus <= une course,
    et le coffre seul (6 par jour, chaque jour) ne paie jamais la zone suivante en moins de 10 jours ni plus de 65 % de son
    prix en 7 jours (la zone exige en plus les 5 niveaux de son ile : les pieces seules n'ouvrent rien)."""
    here = os.path.dirname(os.path.abspath(__file__))
    text = open(os.path.join(here, "..", "src", "ReplicatedStorage", "WildRush", "Retention.lua"), encoding="utf-8").read()
    chest = _lua_list(text, "Retention.CHEST_COINS")
    bonus = _lua_list(text, "Retention.WEEK_BONUS")
    ref = _lua_list(text, "Retention.BEGINNER_RUN")
    next_zone = [4000, 10000, 16000, 24000, 30000]  # Hub.Zones : Jungle, Glacier, Polar, Antique, puis Arctic (bientot)
    print("## Retention : coffre gratuit (toutes les 4 h) et bonus de l'animal de la semaine\n")
    rows, ok = [], True
    for i, island in enumerate(ISLANDS):
        run = expected_run("Debutant", island)["total"]
        share = chest[i] / run
        per_day = 6 * chest[i]
        days = next_zone[i] / per_day
        week_share = 7 * per_day / next_zone[i]
        good = (1 / 3 <= share <= 1 / 2) and bonus[i] <= run and days >= 10 and week_share <= 0.65 and abs(run - ref[i]) <= 1
        ok = ok and good
        rows.append([island, fmt(run), fmt(chest[i]), f"{share:.2f}".replace(".", ","), fmt(bonus[i]),
                     f"{bonus[i] / run:.2f}".replace(".", ","), fmt(per_day), f"{days:.1f}".replace(".", ","),
                     f"{100 * week_share:.0f} %", "OK" if good else "HORS BORNES"])
    print(table(["Ile", "Course debutant", "Coffre", "Coffre / course", "Bonus semaine", "Bonus / course",
                 "Coffres max / jour", "Jours de coffres pour la zone suivante", "7 jours / prix zone", "Etat"], rows))
    print()
    print("retention : OK" if ok else "retention : HORS BORNES")
    if not ok:
        sys.exit(1)


SECTIONS = {
    "constants": section_constants, "runs": section_runs, "secondchance": section_secondchance, "crates": section_crates, "zoo": section_zoo,
    "offline": section_offline, "balance": section_balance, "rarity": section_rarity, "levels": section_levels,
    "sims": section_sims, "global": section_global, "habitats": section_habitats,
}
OPTIONAL = {"luasync": section_luasync, "retention": section_retention}  # hors « all » (lit le code)

if __name__ == "__main__":
    wanted = "all"
    if "--section" in sys.argv:
        wanted = sys.argv[sys.argv.index("--section") + 1]
    for name, fn in SECTIONS.items():
        if wanted in ("all", name):
            fn()
    if wanted in OPTIONAL:
        OPTIONAL[wanted]()
