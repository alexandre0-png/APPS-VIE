-- Tests Lune : ErrorText (table unique des refus, mise au propre des messages du serveur) et Launch (drapeaux de sortie).
local process = require("@lune/process")
local fs = require("@lune/fs")
local ErrorText = require("../src/ReplicatedStorage/WildRush/ErrorText")
local Launch = require("../src/ReplicatedStorage/WildRush/Launch")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local ZooUIModel = require("../src/ReplicatedStorage/WildRush/ZooUIModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local ctx = { InRun = false, Zones = Hub.Zones }
local function msg(raw, inRun)
	return ErrorText.serverMessage(raw, { InRun = inRun == true, Zones = Hub.Zones })
end

-- 1. raisons demandees : toutes traduites, phrases courtes, jamais le code
local codes = {
	"not_enough_coins",
	"solde_insuffisant",
	"locked_island",
	"credits_paused",
	"already_rewarded",
	"bad_receipt",
	"ephemeral",
	"unknown_product",
	"zoo_unavailable",
	"limite_course",
	"deja_utilisee",
	"profil_absent",
	"aucune_caisse",
	"deja_reclamee",
	"incomplete",
	"skin non possede",
	"espece non decouverte",
}
for _, code in ipairs(codes) do
	local t = ErrorText.text(code)
	check(
		"raison traduite : " .. code,
		t ~= ErrorText.FALLBACK and t:find(code, 1, true) == nil and (utf8.len(t) or #t) <= ErrorText.MAX_LEN
	)
end
for code, phrase in pairs(ErrorText.REASONS) do
	check("aucune phrase ne contient de code brut : " .. code, not ErrorText.hasRawCode(phrase))
	check("phrase <= 60 caracteres : " .. code, (utf8.len(phrase) or #phrase) <= ErrorText.MAX_LEN)
end
check("raison inconnue : phrase generique", ErrorText.text("zzz_raw") == ErrorText.FALLBACK)
check(
	"raison non texte : phrase generique",
	ErrorText.text(nil) == ErrorText.FALLBACK and ErrorText.text(12) == ErrorText.FALLBACK
)
check("ZooUIModel utilise la meme table", ZooUIModel.REASONS == ErrorText.REASONS)

-- 2. messages du serveur reels (textes copies des appels FireClient / notify du serveur)
check("SKIN : raison convertie", msg("SKIN : skin non possede") == "Tu ne possèdes pas ce skin.")
check("ALBUM : raison convertie", msg("ALBUM : espece non decouverte") == "Espèce pas encore découverte.")
check(
	"seconde chance : solde insuffisant",
	msg("Seconde chance impossible : solde_insuffisant") == "Pas assez de pièces pour une seconde chance."
)
check("amelioration : code du zoo", msg("Amélioration impossible : not_enough_coins") == "Pièces insuffisantes.")
check("mission : code brut", msg("Mission non réclamable : deja_reclamee") == "Récompense déjà réclamée.")
check("prefixe connu + code inconnu : phrase generique", msg("SKIN : zzz_inconnu") == ErrorText.FALLBACK)
check(
	"NOUVELLE ZONE : nom francais, pas l'identifiant",
	msg("NOUVELLE ZONE : AQUATIC — LE BATEAU ÉVOLUE !") == "NOUVELLE ÎLE : OCÉAN MYSTÉRIEUX" -- volet ecritures : « île » partout, majuscules accentuees
)
check(
	"NOUVELLE ZONE : identifiant inconnu = texte sur",
	msg("NOUVELLE ZONE : XYZ — LE BATEAU ÉVOLUE !") == "NOUVELLE ÎLE : OUVERTE"
)
check(
	"zone impossible : ile non terminee",
	msg("Zone impossible : objectifs de l’île non terminés : Jungle") == "Termine d’abord l’île Jungle."
)
check(
	"pause des credits : texte court",
	msg("Récompenses en pause (synchronisation de ta session), réessaie dans un instant.")
		== ErrorText.REASONS.credits_paused
)
check(
	"recompense du boss en attente : <= 60 caracteres",
	(
		utf8.len(
			msg("Récompense du boss en attente (synchronisation de ta session) : elle sera versée dans un instant.")
		) or 99
	) <= 60
)
check(
	"bavardage de course masque",
	msg("CHARGE !", true) == nil and msg("MIAM !") == nil and msg("Obstacle détruit !") == nil
)
check(
	"sauvegarde indisponible : laissee a la pastille",
	msg("Sauvegarde indisponible : cette partie ne sera pas enregistrée.") == nil
)
check(
	"niveau valide : version courte",
	msg("NIVEAU 2 VALIDÉ (Savane) : +250 pièces + caisse Améliorée (à ouvrir sur la carte)")
		== "NIVEAU 2 VALIDÉ : +250 pièces + caisse"
)
check("mission de course en course : masquee", msg("MISSION : Sauter 3 fois (+40 pièces)", true) == nil)
check(
	"multiplicateur typographique",
	msg("Récompense du jour : +100 pièces (Mule x2)") == "Récompense du jour : +100 pièces (Mule ×2)"
)
check("message normal garde", msg("Habitat amélioré !") == "Habitat amélioré !")
check("non texte = rien", ErrorText.serverMessage(nil, ctx) == nil and ErrorText.serverMessage({}, ctx) == nil)
local long = msg(string.rep("mot ", 30))
check("message long raccourci au mot", long ~= nil and (utf8.len(long) or 99) <= 61 and long:sub(-3) == "…")
check("code brut residuel inconnu -> phrase generique", msg("Erreur : quelque_chose_cassé") == ErrorText.FALLBACK)
check("code brut residuel connu -> traduit", msg("Note : bad_receipt") == "Note : Achat non reconnu, réessaie.")
-- balayage : aucun message (y compris les prefixes connus suivis de tous les codes) ne laisse passer un code brut
local leak = nil
for code in pairs(ErrorText.REASONS) do
	for _, prefix in ipairs({ "SKIN : ", "ALBUM : ", "Seconde chance impossible : ", "Amélioration impossible : " }) do
		local out = msg(prefix .. code)
		if out and ErrorText.hasRawCode(out) then
			leak = prefix .. code
		end
	end
end
check("aucune fuite de code brut (" .. tostring(leak) .. ")", leak == nil)

-- 3. Launch : drapeaux de sortie basique
local F = Launch.Flags
check(
	"drapeaux : valeurs de sortie basique",
	F.PHOTO == false
		and F.ANGER_BAR == false
		and F.SEASON_COUNTER == false
		and F.TARGET_BANNER == false
		and F.ZOO_TABS_ADVANCED == false
		and F.MISSIONS_WEEKLY == false
		and F.ACHIEVEMENTS == false
		and F.END_BUTTONS_EXTRA == false
		and F.BOSS_LINE_PERMANENT == false
		and F.SOON_ITEMS == false
		and F.PURCHASE_BANNERS_IN_MISSIONS == true
		and F.DIAGNOSTICS == false
)
check("drapeau inconnu = false (jamais d'erreur)", Launch.on("NOPE") == false and Launch.on("DIAGNOSTICS") == false)
-- chaque drapeau est reellement lu par le client (sinon il ne servirait a rien)
do
	local dir = "src/StarterPlayer/StarterPlayerScripts/"
	local all = ""
	for _, name in ipairs(fs.readDir(dir)) do
		if name:match("%.lua$") then
			all ..= fs.readFile(dir .. name)
		end
	end
	for name in pairs(F) do
		check("drapeau lu par le client : " .. name, all:find('"' .. name .. '"', 1, true) ~= nil)
	end
end

print(string.format("errortext : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
