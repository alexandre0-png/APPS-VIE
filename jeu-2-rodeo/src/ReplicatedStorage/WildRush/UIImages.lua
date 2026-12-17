-- UIImages : images d'interface rendues avec Blender (lot art4 blender/v5_icones.py, lot pictos blender/v5_pictos.py),
-- televersees en Image (Open Cloud).
-- FICHIER GENERE par tools/blender/gen_uiimages.py depuis art/out/icones/ids_icones.json et art/out/pictos/ids_pictos.json :
-- ne pas editer a la main.
-- Seuls les ids « Approved » figurent ici. Repli : UIImages.get(nom) renvoie nil si l'image manque ; l'UI garde
-- alors sa forme dessinee (texte, emoji, Frame). Les grandes images (coffres, caisse, especes) sont en 512 px ;
-- le logo est en 1024x512, la banniere d'evenement en 1024x256 (centre vide pour le texte).
local UIImages = {}

UIImages.Icons = {
	album = "rbxassetid://76849765199834",
	banniere_evenement = "rbxassetid://76036904698592",
	billet_zoo = "rbxassetid://129096919703228",
	boutique = "rbxassetid://118137553892994",
	cadenas = "rbxassetid://138401162101544",
	caisse_argent = "rbxassetid://117174633061346",
	carte = "rbxassetid://99612019594475",
	chapeau_cowboy = "rbxassetid://81176030532189",
	cle = "rbxassetid://89589685878118",
	coche = "rbxassetid://134309236724828",
	coeur = "rbxassetid://129372285792990",
	coffre_ferme = "rbxassetid://109188498172597",
	coffre_ouvert = "rbxassetid://70419978934607",
	couronne = "rbxassetid://116237232438610",
	croix = "rbxassetid://82993894630785",
	espece_autruche = "rbxassetid://123481979061376",
	espece_buffle = "rbxassetid://128958972032841",
	espece_crocodile = "rbxassetid://75357649805258",
	espece_elephant = "rbxassetid://87329719312649",
	espece_girafe = "rbxassetid://118197666402826",
	espece_gorille = "rbxassetid://100610032056536",
	espece_hippopotame = "rbxassetid://94592509760763",
	espece_lion = "rbxassetid://86108598869379",
	espece_rhinoceros = "rbxassetid://138724223559866",
	espece_tigre = "rbxassetid://87870355235785",
	espece_vautour = "rbxassetid://132121375176125",
	espece_zebre = "rbxassetid://121106385286294",
	etoile = "rbxassetid://91057366693638",
	exclamation = "rbxassetid://92250352697612",
	fleche_droite = "rbxassetid://73736195579723",
	fleche_gauche = "rbxassetid://137308990627495",
	gemme = "rbxassetid://137331777668790",
	logo_wild_rush = "rbxassetid://115522154951949",
	missions = "rbxassetid://81298519022946",
	notif_alerte = "rbxassetid://91823951850864",
	notif_nouveau = "rbxassetid://73987728109457",
	notif_pastille = "rbxassetid://80143603389917",
	parametres = "rbxassetid://103864108865153",
	patte = "rbxassetid://85179172747272",
	piece = "rbxassetid://79739828544288",
	pot_peinture = "rbxassetid://102115484724347",
	question = "rbxassetid://88796120554873",
	trophee = "rbxassetid://121024406320395",
	zoo_maison = "rbxassetid://140169549051337",
	-- lot pictos (blender/v5_pictos.py) : statuts, compteurs, avantages, raretes, biomes, cadres, niveaux, pastilles
	-- (usage de chaque cle : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-PICTOS.md)
	amelioration_possible = "rbxassetid://139245481542449",
	biome_banquise = "rbxassetid://87119475396575",
	biome_jungle = "rbxassetid://114922515905459",
	biome_montagne = "rbxassetid://126965944112310",
	biome_ruines = "rbxassetid://109471317494363",
	biome_savane = "rbxassetid://76706075396694",
	boss_crane = "rbxassetid://119262685932451",
	cadre_commun = "rbxassetid://125502694827701",
	cadre_epique = "rbxassetid://71387841785174",
	cadre_legendaire = "rbxassetid://91682039370557",
	cadre_rare = "rbxassetid://98176994214007",
	caisse = "rbxassetid://120503356781156",
	calendrier = "rbxassetid://87761853338555",
	distance = "rbxassetid://104810541617997",
	especes_capturees = "rbxassetid://107172578227247",
	especes_rencontrees = "rbxassetid://108312446478754",
	etat_bloque = "rbxassetid://87559028030903",
	etat_pret = "rbxassetid://92358290485498",
	etat_termine = "rbxassetid://91729850768695",
	explorations = "rbxassetid://115305833449010",
	ile_a_venir = "rbxassetid://71246392749204",
	ile_actuelle = "rbxassetid://120299777381768",
	ile_terminee = "rbxassetid://105944377700320",
	jeton_amelioration = "rbxassetid://74718142847304",
	mission_hebdo = "rbxassetid://128273885673768",
	mission_journaliere = "rbxassetid://136181557620003",
	niveau_1 = "rbxassetid://98132069510308",
	niveau_2 = "rbxassetid://97357340910498",
	niveau_3 = "rbxassetid://82950666489921",
	niveau_4 = "rbxassetid://125988618163629",
	niveau_5 = "rbxassetid://99773845440688",
	niveau_6 = "rbxassetid://95617613038751",
	niveau_7 = "rbxassetid://117142082585801",
	niveau_8 = "rbxassetid://88043444473129",
	niveau_9 = "rbxassetid://72289111846746",
	niveau_habitat = "rbxassetid://89902908883322",
	niveau_max = "rbxassetid://92347716078021",
	obj_courir = "rbxassetid://132775228339394",
	obj_sauter = "rbxassetid://88604037355721",
	obj_variantes = "rbxassetid://136680659160286",
	objectif_en_cours = "rbxassetid://129678633895409",
	objectif_termine = "rbxassetid://130465342230906",
	perk_aimant = "rbxassetid://81970829072672",
	perk_bouclier = "rbxassetid://100652966319751",
	perk_eclair = "rbxassetid://129485694431662",
	perk_lasso_grand = "rbxassetid://71515303620286",
	perk_sac_pieces = "rbxassetid://75519234482782",
	perk_saut = "rbxassetid://103488700870956",
	pieces_minute = "rbxassetid://97274656913543",
	rarete_commun = "rbxassetid://97992795607457",
	rarete_epique = "rbxassetid://132289342621897",
	rarete_legendaire = "rbxassetid://130764586256242",
	rarete_rare = "rbxassetid://111261398912923",
	recompense_prete = "rbxassetid://111296582412288",
	succes = "rbxassetid://77758155260883",
	-- lot identite des menus (tools/blender/v9_identite.py) : planches, papier, ruban, boutons, tampons, medaillon
	-- (usage : obsidian-studio/Jeux/Jeu-2-Rodeo-IDENTITE-MENUS.md, module MenuSkin)
	id_bouton_planche = "rbxassetid://79028196915248",
	id_cadre_planche = "rbxassetid://111936271719878",
	id_corde_h = "rbxassetid://88609106268093",
	id_corde_v = "rbxassetid://77202181266964",
	id_couture_h = "rbxassetid://103490239123092",
	id_couture_v = "rbxassetid://128586360078246",
	id_etoile_sherif = "rbxassetid://99123056207715",
	id_medaillon_fer = "rbxassetid://124224602483046",
	id_motif_bandana = "rbxassetid://101661383845730",
	id_ombre_creux = "rbxassetid://83578877250369",
	id_papier_carte = "rbxassetid://102078944295265",
	id_planches_fond = "rbxassetid://139659862947820",
	id_rivet = "rbxassetid://84270684076586",
	id_ruban_titre = "rbxassetid://110879910885364",
	id_tampon_etat = "rbxassetid://122195509657544",
}

-- Vignettes d'album par identifiant d'espece du jeu (AnimalConfig).
UIImages.Species = {
	Buffalo = UIImages.Icons.espece_buffle,
	Crocodile = UIImages.Icons.espece_crocodile,
	Elephant = UIImages.Icons.espece_elephant,
	Giraffe = UIImages.Icons.espece_girafe,
	Gorilla = UIImages.Icons.espece_gorille,
	Hippo = UIImages.Icons.espece_hippopotame,
	Lion = UIImages.Icons.espece_lion,
	Ostrich = UIImages.Icons.espece_autruche,
	Rhino = UIImages.Icons.espece_rhinoceros,
	Tiger = UIImages.Icons.espece_tigre,
	Vulture = UIImages.Icons.espece_vautour,
	Zebra = UIImages.Icons.espece_zebre,
}

-- Renvoie l'id d'image (« rbxassetid://... ») ou nil si l'icone n'existe pas ou n'est pas approuvee.
function UIImages.get(name: string): string?
	return UIImages.Icons[name]
end

-- Affecte l'image a un ImageLabel/ImageButton si elle existe ; renvoie true si c'est fait (sinon l'UI garde son repli).
function UIImages.apply(target: any, name: string): boolean
	local id = UIImages.Icons[name]
	if id == nil or target == nil then
		return false
	end
	target.Image = id
	return true
end

return UIImages
