-- ModuleScript : ReplicatedStorage/Shared/PetAnimMap (lot 19 : copie de roblox/blender/animations/PetAnimMap.lua, commit 1d9f557, adaptée pour Lua 5.x).
-- Les noms de modèles du jeu (« PetChat_v2 », « pet_loup_gris_v2 ») se résolvent par PetAnim.familyOf (suffixe _v2 retiré).
-- PetAnimMap : table de correspondance espece -> famille morphologique -> variantes d'attaque (Attack1 melee / Attack2 special).
-- Pur (aucune dependance Roblox). Les 91 especes viennent de pets_v2/bestiary_spec.txt + bestiary_spec_mythique.txt ; les noms de clips viennent de
-- roblox/publication/PLAN_MISES_A_JOUR.md section 5 (panel de 50 animations : voir PLAN_CLIP pour les 23 clips d'attaque / combat couverts).
local M = {}

-- "id = famille : variante Attack1 : variante Attack2"
local RAW = {
	-- bestiaire de base (PetXxx)
	"PetPoussin=bird:peck:screech",
	"PetHamster=quad:claw:stomp",
	"PetLapin=quad:claw:stomp",
	"PetChat=quad:claw:howl",
	"PetChien=quad:bite:howl",
	"PetRenard=quad:pounce:howl",
	"PetPanda=quad:claw:stomp",
	"PetHibou=bird:peck:screech",
	"PetManchot=swim:slam:jet",
	"PetLion=quad:pounce:howl",
	"PetTigre=quad:claw:howl",
	"PetLicorne=quad:headbutt:stomp",
	"PetDragon=serpent:whip:breath",
	"PetTRex=biped:stomp:roar",
	"PetKraken=squid:lash:jet",
	"PetAlien=biped:punch:stare",
	"PetCalmar=squid:lash:jet",
	"PetWyrm=serpent:bite:breath",
	-- bestiaire v2
	"pet_souris=quad:claw:stomp",
	"pet_grenouille=frog:tongue:leap",
	"pet_canard=bird:peck:gust",
	"pet_escargot=shell:ram:retreat",
	"pet_bebe_phoque=swim:slam:jet",
	"pet_abeille=bug:sting:buzz",
	"pet_coccinelle=bug:ram:buzz",
	"pet_tortue=shell:bite:retreat",
	"pet_cochon=quad:headbutt:stomp",
	"pet_mouton=quad:headbutt:stomp",
	"pet_herisson=quad:headbutt:stomp",
	"pet_chauve_souris=bird:wingslap:screech",
	"pet_perroquet=bird:peck:screech",
	"pet_salamandre=serpent:whip:breath",
	"pet_lievre_arctique=quad:claw:stomp",
	"pet_ecureuil_etincelle=quad:claw:stomp",
	"pet_castor=quad:bite:stomp",
	"pet_crocodile=serpent:bite:hiss",
	"pet_cheval=quad:headbutt:stomp",
	"pet_loup_gris=quad:bite:howl",
	"pet_koala=quad:claw:stomp",
	"pet_morse=swim:slam:jet",
	"pet_aigle=bird:peck:screech",
	"pet_anguille_electrique=serpent:whip:hiss",
	"pet_ours_brun=quad:claw:stomp",
	"pet_requin=swim:bite:jet",
	"pet_cameleon=frog:tongue:croak",
	"pet_renne=quad:headbutt:stomp",
	"pet_belier_ardent=quad:headbutt:stomp",
	"pet_lynx_tonnerre=quad:pounce:howl",
	"pet_flamant_rose=bird:peck:gust",
	"pet_leopard_des_neiges=quad:pounce:howl",
	"pet_requin_eclair=swim:bite:spiral",
	"pet_griffon=bird:wingslap:screech",
	"pet_mammouth=quad:headbutt:stomp",
	"pet_pegase=bird:wingslap:gust",
	"pet_panthere_d_ombre=quad:pounce:howl",
	"pet_phenix_de_feu=bird:wingslap:gust",
	"pet_loup_de_glace=quad:bite:howl",
	"pet_hydre_des_marais=serpent:bite:breath",
	"pet_golem_de_pierre=biped:punch:roar",
	"pet_tigre_aile_a_runes=quad:pounce:howl",
	-- mythiques
	"pet_serpent_foudre=serpent:whip:breath",
	"pet_loup_de_cristaux=quad:bite:howl",
	"pet_renard_a_neuf_queues=quad:pounce:howl",
	"pet_dragon_de_lave=serpent:whip:breath",
	"pet_oiseau_tonnerre=bird:wingslap:screech",
	"pet_chimere_d_ombre=quad:bite:howl",
	"pet_demon_enchaine=biped:punch:roar",
	"pet_phenix_solaire=bird:wingslap:gust",
	"pet_leviathan=swim:slam:jet",
	"pet_dragon_de_cristal=serpent:whip:breath",
	"pet_titan_de_l_orage=biped:stomp:roar",
	-- saisonniers / legendaires
	"pet_loup_garou_citrouille=quad:claw:howl",
	"pet_renne_etoile=quad:headbutt:stomp",
	"pet_corbeau_couronne=bird:peck:screech",
	"pet_seraphin_lion=quad:pounce:howl",
	"pet_dragon_celeste=serpent:whip:breath",
	"pet_qilin_sacre=quad:headbutt:stomp",
	"pet_baleine_des_etoiles=swim:slam:jet",
	"pet_cerbere=quad:bite:howl",
	"pet_basilic=serpent:bite:hiss",
	"pet_manticore=quad:pounce:howl",
	"pet_araignee_geante=arachn:fang:web",
	"pet_scorpion_abysses=arachn:pincer:drain",
	"pet_yeti=biped:punch:roar",
	"pet_minotaure=biped:charge:roar",
	"pet_sphinx=biped:punch:stare",
	"pet_dragon_squelette=serpent:whip:breath",
	"pet_fenrir=quad:bite:howl",
	"pet_wendigo=biped:punch:drain",
	"pet_kelpie=quad:bite:stomp",
	"pet_faucheur=biped:punch:drain",
}

M.SPECIES = {}
for _, row in pairs(RAW) do
	local id, fam, a1, a2 = string.match(row, "^([%w_]+)=(%a+):(%a+):(%a+)$")
	if id then
		M.SPECIES[string.lower(id)] = { family = fam, a1 = a1, a2 = a2 }
	end
end
M.RAW_COUNT = #RAW

-- Clips du panel de 50 (PLAN_MISES_A_JOUR.md section 5) couverts par famille/etat/variante. hit_flinch -> Hurt, faint -> Faint (toutes familles).
M.PLAN_CLIP = {
	quad = { pounce = "q_pounce", bite = "q_bite_lunge", claw = "q_claw_swipe", headbutt = "q_headbutt", stomp = "q_stomp_charge", howl = "q_howl" },
	bird = { peck = "o_dive_peck", wingslap = "o_flap_gust", screech = "o_screech", gust = "o_flap_gust" },
	serpent = { whip = "r_tail_whip", bite = "r_tail_whip", breath = "r_breath", hiss = "r_roar" },
	squid = { lash = "a_tentacle_lash", slam = "a_tentacle_lash", jet = "a_water_jet", flare = "a_ink_cloud" },
	bug = { sting = "i_pincer_snap", ram = "i_pincer_snap", buzz = "m_float_drift" },
	shell = { ram = "q_headbutt", bite = "q_bite_lunge", spin = "q_roll_curl", retreat = "r_shell_retreat" },
	swim = { bite = "q_bite_lunge", slam = "r_tail_whip", jet = "a_water_jet", spiral = "a_swim_wave" },
	frog = { tongue = "r_tongue_snap", hop = "q_pounce", leap = "q_pounce", croak = "r_roar" },
	biped = { punch = "q_claw_swipe", charge = "m_horn_charge", stomp = "r_stomp_quake", roar = "r_roar", stare = "m_riddle_stare", drain = "m_soul_drain" },
	arachn = { pincer = "i_pincer_snap", sting = "i_pincer_snap", fang = "q_bite_lunge", web = "i_web_shot", drain = "m_soul_drain" },
	common = { Hurt = "hit_flinch", Faint = "faint" },
}

-- Normalise un nom de modele / d'attribut Species ("PetChat", "pet_chat", "pet_chat_2", "Chat") -> entree ou nil.
function M.lookup(name)
	if not name then
		return nil
	end
	local n = string.gsub(string.lower(name), "[%s%-]+", "_")
	n = string.gsub(n, "_%d+$", "") -- suffixe numerique d'instance
	local bare = string.gsub(n, "^pet_?", "")
	return M.SPECIES[n] or M.SPECIES["pet_" .. bare] or M.SPECIES["pet" .. bare]
end

-- Famille par defaut d'un modele inconnu (aucun crash : quad).
M.FALLBACK = { family = "quad", a1 = "pounce", a2 = "howl" }

return M
