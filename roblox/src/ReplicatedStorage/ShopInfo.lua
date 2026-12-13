-- ModuleScript : ReplicatedStorage/Shared/ShopInfo (LOT 16, boutique pure : DONNÉES seulement, aucun service Roblox)
-- Une fiche par achat, clé = clé de Config.PRODUCTS / Config.PASSES. Source : Assets/ACHATS_DEFINITIONS.md (titre <= 28 caractères, définition <= 90).
-- Champs : cat (catégorie, voir Shop.CATEGORIES), icon (clé de Config.ICONS), title, def (définition courte), detail (durée, ce qui est aléatoire ou fixe, prérequis),
--   notDo (« ce que l'achat ne fait PAS »), chance (texte « hasard / fixe »), limit ("achat unique" | "aucune limite" | "achat unique par saison" ; protections : "jusqu'au niveau 2 en Robux, 3 par jour"), also (autres catégories à renvoyer, « voir aussi »).
-- Règles (vérifiées par tests/shop.luau) : aucun champ vide, aucune promesse (de gain, de force, de protection), aucune fausse urgence, aucune limite autre que « achat unique » (sauf les protections, limitées par décision du lot 22).
local I = {}

local NO_POWER = "ne donne aucune force en combat et ne protège pas du vol"
local EGG_PLACE = "Il faut une place libre dans ta base ou ton sac : sinon l'achat est refusé AVANT paiement (« fais de la place »). Si une course survient après paiement, l'œuf va dans le coffre de débordement, rien n'est perdu."
-- Lot 18 : `chance` = « Contenu » affiché sur la fiche : toujours EXACT (plus aucun hasard payant). Le nom du champ est gardé (compatibilité des fiches).
local EXACT = "aucun hasard : contenu exact, affiché avant l'achat"
local PACK_EXACT = "aucun hasard : chaque œuf du pack contient la créature indiquée (taille Normale, sans mutation, niveau 1)"
local EGG_EXACT = "aucun hasard : tu choisis la créature, tu reçois exactement celle-là (taille Normale, sans mutation, niveau 1)"

local function egg(tier, name, detailHead, notDoText)
	return {
		cat = "eggs", icon = "egg_r" .. tier, title = "Œuf " .. name,
		def = "Œuf garanti " .. name .. " : tu choisis la créature exacte avant de payer.",
		detail = detailHead .. " Deux façons de choisir : trois créatures du jour (renouvelées à minuit UTC) ou la liste complète de la rareté. Fiche de chaque créature : nom, rareté, revenu, stats de niveau 1, type et capacité. " .. EGG_PLACE,
		notDo = notDoText or "ne donne aucune force en combat (niveau 1 : la force vient du niveau gagné en jouant) et ne protège pas du vol",
		chance = EGG_EXACT, limit = "aucune limite", also = {},
	}
end

local FIXED_HEAD = "Œuf GARANTI : la créature choisie éclot avec l'animation habituelle, taille Normale, sans mutation."

---------------------------------------------------------------- Œufs (lot 18 : paliers de prix d'œufs GARANTIS, systèmes A et B)
I.EggR2 = egg(2, "Peu commun", FIXED_HEAD)
I.EggR3 = egg(3, "Rare", FIXED_HEAD)
I.EggR4 = egg(4, "Épique", FIXED_HEAD)
I.EggR5 = egg(5, "Légendaire", FIXED_HEAD)
I.ExclusiveEgg = egg(6, "Mythique", FIXED_HEAD .. " Palier Mythique (ancien nom « Œuf exclusif Mythique ») : à ne pas confondre avec l'Œuf Exclusif (rareté Exclusif).")
I.EggR7 = egg(7, "Ultra Rare", FIXED_HEAD)
I.EggSecret = egg(8, "Secret", FIXED_HEAD .. " Achat direct à prix élevé. Masqué tant qu'aucune créature Secret n'est publiée.")
I.EggExclusive = egg(9, "Exclusif", FIXED_HEAD .. " Les créatures Exclusif sont liées à une fenêtre (fête limitée ou saison du passe de combat) : l'œuf n'est en vente que pendant une fenêtre ouverte, avec les créatures de cette fenêtre. Masqué hors fenêtre.", "ne donne aucune force en combat, ne protège pas du vol et rapporte moins qu'un Secret")
I.EggDivine = egg(10, "Divin", FIXED_HEAD .. " Achat direct à prix élevé. Masqué tant qu'aucune créature Divin n'est publiée.")

---------------------------------------------------------------- Confort & boosts (lot 18 : avantages FIXES, plus aucune chance vendue)
I.LuckPotionMini = {
	cat = "luck", icon = "r_boost_vitesse", title = "Potion express",
	def = "Tout de suite : le temps d'incubation restant de tes œufs est divisé par 2.",
	detail = "Chaque œuf en incubation dans ta base éclot deux fois plus tôt (exemple : 8 min restantes deviennent 4 min). Refusée AVANT paiement si aucun œuf n'incube. Ne change pas ce qui sort des œufs.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "aucune limite", also = { "eggs" },
}
I.LuckPotion = {
	cat = "luck", icon = "r_boost_revenu", title = "Potion de pièces",
	def = "Tes revenus de pièces sont doublés pendant 15 minutes.",
	detail = "Revenus x2 pendant 15 min (même règle que Double pièces). Les durées s'ajoutent. Si tu as déjà Revenus x2 à vie, les deux se multiplient.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "aucune limite", also = { "coins" },
}
I.GoldenBelt = { -- ancienne offre RETIRÉE de la vente (jamais affichée) : un reçu tardif est livré en pluie de pièces
	cat = "luck", icon = "r_boost_revenu", title = "Ancienne pluie de pièces",
	def = "Offre retirée : un achat déjà payé est livré en pluie de pièces (10 min, x1,5 pour tous).",
	detail = "Cette offre n'est plus vendue. Un achat déjà payé est livré en pluie de pièces : revenus x1,5 pendant 10 minutes pour TOUS les joueurs du serveur.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "aucune limite", also = { "coins" },
}
I.ServerLuck = {
	cat = "luck", icon = "r_boost_revenu", title = "Pluie de pièces pour tous",
	def = "Pendant 10 min, tous les joueurs du serveur gagnent x1,5 pièces.",
	detail = "Le bonus profite à TOUS les joueurs présents sur le serveur, pas seulement à toi (ton nom est remercié). Revenus x1,5 pendant 10 minutes : c'est la durée du bonus, pas une pression pour acheter. Durées cumulables.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "aucune limite", also = { "coins" },
}
I.DoubleLuck = {
	cat = "luck", icon = "r_boost_revenu", title = "Double pièces",
	def = "Tes revenus de pièces sont doublés pendant 30 minutes.",
	detail = "Revenus x2 pendant 30 min. Les durées s'ajoutent (deux achats = 1 h). Si tu as déjà Revenus x2 à vie, les deux se multiplient.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "aucune limite", also = { "coins" },
}
I.Lucky = {
	cat = "luck", icon = "r_boost_revenu", title = "Revenus +10 %",
	def = "Tes revenus de pièces augmentent de 10 %, pour toujours.",
	detail = "Ancien passe « Chance +10 % » : ses propriétaires le gardent avec ce nouvel avantage (revenus x1,1 à vie). Il ne change rien au contenu des œufs.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "achat unique", also = { "coins" },
}
I.Fast = {
	cat = "luck", icon = "r_boost_vitesse", title = "Éclosion rapide",
	def = "Tes œufs éclosent 25 % plus vite, pour toujours.",
	detail = "Réduit le temps d'éclosion de 25 %, à vie. Ne change ni la rareté ni le contenu des œufs.",
	notDo = "ne donne aucune force en combat et ne change pas ce qui sort des œufs", chance = EXACT, limit = "achat unique", also = {},
}
I.Speed = {
	cat = "luck", icon = "r_boost_vitesse", title = "Vitesse +20 %",
	def = "Tu cours 20 % plus vite, pour toujours.",
	detail = "Ta vitesse de course est multipliée par 1,2, à vie. Elle ne rend pas le vol automatique : les gardiens et les autres joueurs restent là.",
	notDo = "ne donne pas de force en combat et ne protège pas du vol", chance = EXACT, limit = "achat unique", also = {},
}
I.PrivateBelt = { -- ancien passe RETIRÉ de la vente (jamais affiché)
	cat = "luck", icon = "egg_r2", title = "Ancien passe (retiré)",
	def = "Offre retirée de la vente : elle ne donne plus aucun avantage en jeu.",
	detail = "Ce passe n'est plus vendu et ne donne plus aucun avantage en jeu.",
	notDo = NO_POWER, chance = EXACT, limit = "achat unique", also = {},
}
I.Lucky2 = {
	cat = "luck", icon = "ui_etoile", title = "Confort+",
	def = "Pour toujours : revenus +15 % et éclosion 10 % plus rapide.",
	detail = "Ancien passe « Chance +10 % II » : ses propriétaires le gardent avec ce nouvel avantage. Revenus x1,15 et temps d'éclosion x0,9, à vie. Ne change rien au contenu des œufs.",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = EXACT, limit = "achat unique", also = { "coins" },
}

---------------------------------------------------------------- Pièces
I.CoinPackS = {
	cat = "coins", icon = "r_coins_s", title = "Petit sac de pièces",
	def = "Reçois les revenus de 5 minutes de jeu (au moins 1 000 pièces).",
	detail = "Une somme de pièces égale à 5 min de tes revenus, minimum 1 000. Ce sont des pièces, pas des pets.",
	notDo = "ne donne aucun pet et aucune force", chance = EXACT, limit = "aucune limite", also = {},
}
I.CoinPack = {
	cat = "coins", icon = "r_coins_m", title = "Sac de pièces",
	def = "Reçois les revenus de 20 minutes de jeu (au moins 5 000 pièces).",
	detail = "Une somme égale à 20 min de tes revenus, minimum 5 000 pièces. Ce sont des pièces, pas des pets.",
	notDo = "ne donne aucun pet et aucune force", chance = EXACT, limit = "aucune limite", also = {},
}
I.Coins2x = {
	cat = "coins", icon = "r_boost_revenu", title = "Revenus x2",
	def = "Tes pets rapportent deux fois plus de pièces, pour toujours.",
	detail = "Double tous tes revenus de pièces, à vie, une seule fois pour tout le compte.",
	notDo = "ne donne aucune force en combat, ne donne pas de pets et ne protège pas du vol", chance = EXACT, limit = "achat unique", also = {},
}

---------------------------------------------------------------- Base & confort
I.StreakRestore = {
	cat = "base", icon = "ui_coeur", title = "Sauvetage de série",
	def = "Rétablit ta série de connexion quand elle va se perdre.",
	detail = "Quand un deuxième jour manqué va casser ta série, tu peux la sauver. Il existe un moyen gratuit : finir les 3 quêtes du jour. Proposé seulement quand la série est en danger.",
	notDo = "ne donne aucun œuf supplémentaire et n'avance pas le calendrier", chance = EXACT, limit = "aucune limite", also = {},
}
I.CalendarCatchup = {
	cat = "base", icon = "r_calendrier", title = "Rattrapage du calendrier",
	def = "Rattrape UN jour manqué du calendrier de 30 jours, au jour de ton choix.",
	detail = "Tu choisis le jour manqué ; la récompense est celle affichée sur la carte. Deux rattrapages gratuits existent (jour de grâce, 3 missions). Rien de payant ne dépend du hasard.",
	notDo = "ne donne rien d'autre que la récompense du jour choisi", chance = EXACT, limit = "aucune limite", also = {},
}
I.InstantHatch = {
	cat = "base", icon = "r_boost_vitesse", title = "Éclosion instantanée",
	def = "Fait éclore tous tes œufs tout de suite, sans attendre.",
	detail = "Tous les œufs qui incubent éclosent maintenant. L'achat ne vend que du temps : chaque œuf donne ce qu'il aurait donné (un œuf garanti donne sa créature, un œuf gagné en jouant suit ses règles habituelles).",
	notDo = "ne change pas le contenu des œufs et ne donne aucune force", chance = "aucun hasard vendu : l'achat fait seulement gagner du temps", limit = "aucune limite", also = { "eggs" },
}
I.EggBagPlus = {
	cat = "base", icon = "r_cadeau", title = "Sac d'œufs +10",
	def = "Ton sac d'œufs passe de 10 à 20 places, pour toujours.",
	detail = "Le sac range les œufs gagnés quand ta base est pleine. Avec ce passe il garde 20 œufs au lieu de 10.",
	notDo = "ne donne aucun œuf et ne protège pas du vol", chance = EXACT, limit = "achat unique", also = {},
}
I.ExtraSlots = {
	cat = "base", icon = "ui_cadenas", title = "+4 emplacements",
	def = "4 places d'œufs en plus dans ta base, pour toujours (jusqu'à 20).",
	detail = "Ajoute 4 emplacements à ta base, à vie, pour un total de 20 au plus avec toutes les améliorations. Utile quand la base est pleine d'œufs ou de pets.",
	notDo = "ne donne aucun pet, aucune force et ne protège pas du vol", chance = EXACT, limit = "achat unique", also = {},
}
I.Collector = {
	cat = "base", icon = "ui_etoile", title = "Collectionneur",
	def = "Un pet suiveur de plus (4 au lieu de 3), plus des aides pour ta collection.",
	detail = "Ajoute un pet suiveur (3 passent à 4), des indices de silhouette dans le bestiaire et un cadre doré sur les compteurs de rareté. Rien de tout cela ne change les œufs.",
	notDo = "ne donne aucune force en combat et ne donne aucun pet", chance = EXACT, limit = "achat unique", also = {},
}
I.VipBase = {
	cat = "base", icon = "ui_bouclier", title = "Base VIP",
	def = "Boucliers d'œufs x2 et bonus quotidien x2, pour toujours.",
	detail = "Les boucliers de tes œufs durent deux fois plus longtemps, et le bonus de pièces de la série quotidienne est doublé. Un bouclier retarde le vol, il ne l'empêche pas indéfiniment.",
	notDo = "n'arrête pas le vol pour toujours et ne donne pas de force en combat", chance = EXACT, limit = "achat unique", also = {},
}

---------------------------------------------------------------- Combat & vol
I.ArenaTickets = {
	cat = "combat", icon = "r_jeton_combat", title = "Ticket d'arène",
	def = "5 combats de tour de plus aujourd'hui, avec récompenses.",
	detail = "Ajoute 5 combats de tour récompensés pour la journée en cours. Les combats restent équitables : rien ne s'achète qui change les stats des pets.",
	notDo = "ne donne aucune force en combat et ne change pas les adversaires", chance = EXACT, limit = "aucune limite", also = {},
}
I.Revive = {
	cat = "combat", icon = "ui_coeur", title = "Relance immédiate",
	def = "Au Château : repars tout de suite où tu es tombé, avec tes points de vie.",
	detail = "Points de vie rétablis, 4 s d'invulnérabilité, la défaite n'est pas comptée. Le retour gratuit au début de la salle reste toujours possible. L'offre dure 20 s : c'est la durée réelle de l'écran de défaite.",
	notDo = "ne donne aucune force permanente et ne change pas le Château", chance = EXACT, limit = "aucune limite", also = {},
}
I.RemoteSteal = {
	cat = "combat", icon = "ui_epee", title = "Corbeau chipeur",
	def = "1 jeton : un corbeau tente de rapporter un œuf d'un joueur du serveur.",
	detail = "Le corbeau vise un œuf en incubation. La victime peut le chasser ; si ça échoue, ton jeton t'est rendu. Règles du vol : 3 vols réussis par jour, protection débutant, bouclier de 5 min après un vol, 20 min de délai par victime, indemnité de 50 % pour la victime. Ton nom de voleur est affiché.",
	notDo = "ne protège pas ta base (les protections s'achètent à part, menu Protections) et ne donne aucune force", chance = "aucun hasard : tu choisis la cible ; la réussite dépend de la réaction de la victime, et le jeton est rendu si le corbeau est chassé", limit = "aucune limite", also = {},
}
I.RemoteStealPack = {
	cat = "combat", icon = "ui_epee", title = "3 Corbeaux chipeurs",
	def = "3 jetons de vol à distance.",
	detail = "Trois jetons identiques au Corbeau chipeur, mêmes règles du vol (3 vols réussis par jour, bouclier de 5 min, 20 min de délai par victime, indemnité de 50 %). Un jeton est rendu si la victime chasse le corbeau.",
	notDo = "ne protège pas ta base (les protections s'achètent à part, menu Protections) et ne donne aucune force", chance = "aucun hasard : tu choisis la cible ; la réussite dépend de la réaction de la victime, et le jeton est rendu si le corbeau est chassé", limit = "aucune limite", also = {},
}

---------------------------------------------------------------- Passe de combat
I.SeasonPremium = {
	cat = "season", icon = "ui_trophee", title = "Passe de combat premium",
	def = "Débloque la piste premium de la saison en cours : œufs, cosmétiques, un pet exclusif.",
	detail = "Valable pour la saison en cours de 60 jours (thème tournant Feu, Glace, Foudre, Ombre, Nature, Ciel). Les paliers déjà atteints sont crédités une seule fois ; réclamation possible 7 jours après la fin. 30 paliers, XP gagnée en combat et en quêtes. Piste premium : œufs jusqu'à Mythique, chacun avec une créature précise affichée sur son palier (taille Normale, sans mutation), une espèce Exclusif FIXE de la saison au palier 30, cosmétiques « Saison N » qui ne reviennent pas. La piste gratuite reste gratuite.",
	notDo = "ne donne aucune force en combat et ne vend pas de niveaux de pets", chance = EXACT .. " (chaque palier premium montre la créature exacte de ses œufs)", limit = "achat unique par saison", also = { "packs" },
}
I.SeasonUpgradePlus = {
	cat = "season", icon = "ui_trophee", title = "Passe de combat + (suite)",
	def = "Pour qui a déjà le premium : ajoute les 10 paliers immédiats (799 - 399 = 400).",
	detail = "Seulement si tu as DÉJÀ le passe de combat premium cette saison : il ajoute les 10 paliers immédiats sans repayer le premium. Sans le premium, il est caché et refusé.",
	notDo = "ne donne aucune force en combat", chance = EXACT, limit = "achat unique par saison", also = {},
}
I.SeasonPremiumPlus = {
	cat = "season", icon = "ui_trophee", title = "Passe de combat + 10 paliers",
	def = "Le passe premium plus 10 paliers de saison tout de suite.",
	detail = "Comme le passe premium, avec en plus 10 paliers immédiats (leurs récompenses sont créditées). Pour qui possède déjà le premium, voir « Passe de combat + (suite) ».",
	notDo = "ne donne aucune force en combat", chance = EXACT, limit = "achat unique par saison", also = { "packs" },
}

---------------------------------------------------------------- Packs
I.StarterPack = {
	cat = "packs", icon = "r_cadeau", title = "Pack de départ",
	def = "Une seule fois : 20 000 pièces, Chat, Chien et Renard garantis, 15 min de Double pièces.",
	detail = "Contient 20 000 pièces, 3 œufs Rares GARANTIS (Chat, Chien, Renard : taille Normale, sans mutation, niveau 1) et 15 min de Double pièces (revenus x2). Achat unique, à vie. " .. EGG_PLACE,
	notDo = NO_POWER, chance = PACK_EXACT, limit = "achat unique", also = { "eggs" },
}
I.BundleLegend = {
	cat = "packs", icon = "r_coffre", title = "Pack Légende",
	def = "Wyrm astral, Lion, Tigre et Licorne garantis, et 60 min de Double pièces.",
	detail = "Contient 4 œufs GARANTIS : Wyrm astral (Ultra Rare), Lion, Tigre et Licorne (Légendaires), taille Normale, sans mutation, niveau 1 ; et 60 min de Double pièces (revenus x2). Moins cher que les parties achetées séparément. " .. EGG_PLACE,
	notDo = NO_POWER, chance = PACK_EXACT, limit = "aucune limite", also = { "eggs", "luck" },
}
I.BundleRoyalNoPass = {
	cat = "packs", icon = "r_coffre", title = "Coffre royal sans passe",
	def = "Pour qui a déjà le premium : Alien, Calmar stellaire, Dragon, T-Rex, Kraken.",
	detail = "Complément pour qui possède déjà le passe de combat premium : mêmes œufs GARANTIS que le Coffre royal (Alien, Calmar stellaire, Dragon, T-Rex, Kraken ; taille Normale, sans mutation), sans repayer le passe (1 499 - 399 = 1 100). Caché et refusé sans le passe premium. " .. EGG_PLACE,
	notDo = NO_POWER, chance = PACK_EXACT, limit = "aucune limite", also = { "eggs", "season" },
}
I.BundleRoyal = {
	cat = "packs", icon = "r_coffre", title = "Coffre royal",
	def = "Alien, Calmar stellaire, Dragon, T-Rex, Kraken garantis et le passe premium.",
	detail = "Contient 5 œufs GARANTIS : Alien et Calmar stellaire (Ultra Rares), Dragon, T-Rex et Kraken (Mythiques), taille Normale, sans mutation, niveau 1 ; et le Passe de combat premium (paliers déjà atteints crédités). Pour qui a déjà le passe premium, ce coffre est remplacé par « Coffre royal sans passe ». " .. EGG_PLACE,
	notDo = NO_POWER, chance = PACK_EXACT, limit = "aucune limite", also = { "eggs", "season" },
}

---------------------------------------------------------------- Cosmétiques
for n = 1, 6 do
	I["EmoteVictory" .. n] = {
		cat = "cosmetics", icon = "r_cosmetique_traine", title = "Pose de victoire " .. n,
		def = "Une animation de victoire pour ton personnage, juste pour le style.",
		detail = "Un geste cosmétique que tu peux jouer après une victoire. Aucun effet sur le jeu. Une fois achetée, elle est à toi pour toujours.",
		notDo = "ne donne aucune force, aucun œuf, aucun bonus", chance = EXACT, limit = "achat unique", also = {},
	}
end

---------------------------------------------------------------- Protections de base (lot 22, produits créés le 2026-12-13) : catégorie « protections »,
-- vendues dans le panneau Protections (pas dans les onglets du kiosque : Shop.catalog ignore cette catégorie). Chiffres = Config.PROTECTIONS
-- (robuxMaxLevel 2, robuxPerDay 3, wearPerLevel 25), vérifiés par tests/protections.luau.
local PROT_DETAIL = "Un achat ajoute 1 niveau à cette installation de ta base (3 niveaux en tout). En Robux : jusqu'au niveau 2 et au plus 3 achats Robux par jour ; le niveau 3 s'achète en pièces seulement. Le total des niveaux installés dépend du niveau de ta maison. Chaque niveau s'use (25 tentatives subies) et l'entretien se paie en pièces. Si le niveau ne peut plus être livré au moment du reçu, l'achat est compensé en pièces."
local function prot(icon, name, effect)
	return {
		cat = "protections", icon = icon, title = name .. " +1 niveau",
		def = name .. " +1 niveau : " .. effect .. ".",
		detail = PROT_DETAIL,
		notDo = "ne rend jamais un vol impossible (un voleur réussit toujours en 2 essais au plus) et ne donne aucune force en combat",
		chance = EXACT, limit = "jusqu'au niveau 2 en Robux, 3 par jour", also = {},
	}
end
I.ProtFence = prot("ui_bouclier", "Clôture", "le voleur met plus longtemps à prendre tes œufs")
I.ProtAlarm = prot("ui_pastille_rouge", "Alarme", "elle sonne à chaque tentative de vol et peut faire fuir le voleur")
I.ProtDoor = prot("ui_cadenas", "Porte renforcée", "le maintien du vol dure plus longtemps")
I.ProtCamera = prot("ui_etoile", "Caméra", "tu vois le nom du voleur et elle peut le décourager")
I.ProtLaser = prot("ui_epee", "Portique laser", "maintien plus long et risque d'échec pour le voleur")
I.ProtGuard = prot("ui_trophee", "Poste de garde", "un garde repousse une partie des tentatives de vol")
I.ProtEFence = prot("ui_victoire_defaite", "Clôture électrique", "maintien plus long et risque d'échec pour le voleur")

return I
