-- UIImages : images d'interface rendues avec Blender (lot art4, blender/v5_icones.py) et televersees en Image (Open Cloud).
-- FICHIER GENERE par tools/blender/gen_uiimages.py depuis art/out/icones/ids_icones.json : ne pas editer a la main.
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
