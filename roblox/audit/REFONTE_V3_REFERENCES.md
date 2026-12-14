# Refonte v3 : références et règles chiffrées (Chipe-Œufs, jeu 3)

Cahier des charges pour les agents `roblox-game-dev`, `roblox-qa-tester`, `roblox-security-reviewer`.
Date : 2026-12-13. Document de recherche : **aucun code n'a été modifié, rien n'a été testé dans Studio**.

## 0. Méthode et honnêteté

- Recherches web faites (Firecrawl et Parallel Search) : docs Roblox Creator Hub, DevForum Roblox, wikis communautaires
  (Grow a Garden, Steal a Brainrot, Bee Swarm, Pet Simulator), aide officielle Pokémon GO. Liste en fin de document.
- Beaucoup de chiffres (tailles de pets, dimensions de cartes, durées d'éclosion des jeux cités) **ne sont publiés nulle part** :
  ils viennent de ma connaissance générale de ces jeux et de vidéos de gameplay, donc ce sont des **estimations** (marquées « estim. »).
  Les cibles proposées sont des choix de design raisonnables, pas des vérités mesurées.
- On s'inspire des principes uniquement : aucun nom, asset, modèle, son ou interface de ces jeux ne doit être copié.

Unités : « px » = pixels d'interface Roblox (offset, ~160 dpi normalisé sur mobile, cf. DevForum). Référence bureau 1920×1080 ;
référence téléphone = preset Studio « Samsung Galaxy A06 » 800×360, zone sûre en jeu ≈ 705×280 (source 4). Vitesse de marche 16 studs/s.

---

## 1. Typographie, tailles d'UI, anti-saturation

### 1.1 Échelle typographique (TextSize en px Roblox, avec `UITextSizeConstraint`)

| Rôle | Bureau 1080p | Téléphone | Règle |
|---|---|---|---|
| Titre de modal | 28-32 | 20-22 | 1 seul par écran, jamais > 36 |
| Sous-titre / nom de pet | 22-24 | 16-18 | |
| Corps / bouton | 18-20 | 14-16 | MinTextSize 14 |
| Légende / compteur secondaire | 14-16 | 12-13 | MinTextSize 12, gras + contour (UIStroke 1-1,5 px) |
| Chiffre HUD (pièces) | 22-26 | 16-18 | police chiffres tabulaires, abrégée (1,2 M) |

- `TextScaled` **interdit sans** `UITextSizeConstraint` (Min 12/14, Max 32). Source : DevForum + guides UI (1, 3, 5). Préférer `TextSize` fixe + `AutomaticSize`
  (TextScaled est ~10x plus coûteux et donne des tailles incohérentes, source 3).
- 2 polices maximum dans tout le jeu (une titre arrondie grasse, une corps lisible). Pas de police fine.
- Texte en monde (`BillboardGui`) : `MaxDistance` ≤ 60 studs, taille ≤ 2,5 studs de haut, jamais `AlwaysOnTop` sauf marqueur de quête actif.

### 1.2 Tailles et zones

- Cible tactile **≥ 44×44 px**, 56 px pour action importante, **8 px** minimum entre deux cibles (sources 1, 4, 5).
- Bouton d'action en jeu (attaque, creuser) : 64 px (≈ taille du bouton saut Roblox, source 4).
- `ScreenInsets = CoreUISafeInsets` pour toute UI interactive ; `None` uniquement pour fonds/fondus sans bouton (sources 2, 4).
- Coins réservés sur mobile : bas-gauche (joystick) et bas-droite **≈ 150×150 px** (saut) : affichage seulement, aucun bouton (source 5).
  Bande du haut ≈ 36-58 px réservée au menu Roblox.
- Rayon d'angle unique pour tout le jeu : 12 px (8-16 accepté). Marge interne des panneaux : 16 px (12-24).

### 1.3 Bandeau de zone (« Bienvenue au Marché »)

- Hauteur max **6 % de l'écran** (≈ 64 px à 1080p, ≤ 28 px de texte sur téléphone), largeur ≤ 40 % de l'écran.
- Durée totale **2,0 s** (fondu 0,25 s + tenue 1,5 s + fondu 0,25 s). Affiché **une seule fois par zone et par session**, pas à chaque passage.
- Position : haut-centre sous la barre Roblox. Jamais au centre de l'écran.

### 1.4 Notifications (toasts)

- **Une seule notification visible à la fois**, file d'attente max 3 ; au-delà on fusionne (« +3 pièces » ×5 → « +15 pièces »).
- Durée 2,5 s (3,5 s si elle contient une action). Largeur ≤ 35 % (bureau) / 60 % (téléphone), hauteur ≤ 56 px.
- Gains de pièces : petit « +N » flottant près du compteur (0,8 s), pas de toast.
- Priorités : erreur/alerte vol > récompense rare > info. Une info basse priorité expire si elle attend > 5 s.

### 1.5 Densité d'écran

- Hors menu ouvert : **au plus 7 blocs d'UI persistants** (monnaie, rail de menu, objectif courant, mini-alerte, boutons contextuels…).
- Un seul modal à la fois ; ouvrir un modal masque toasts et bandeaux (ils attendent).
- Modal : **≤ 70 % largeur × 80 % hauteur** sur bureau, ≤ 92 % × 88 % sur téléphone ; fond assombri 40-50 % ; bouton fermer 44 px dans la zone sûre.
- Texte d'un modal : **≤ 2 lignes** de description ; le reste passe par icônes, jauges, chiffres.
- Ouverture/fermeture : tween 0,15-0,2 s (échelle 0,95 → 1 + fondu). Pas de rebond > 1,05.

---

## 2. Menu principal et méta-jeu

Principe commun aux jeux de référence (Pet Simulator 99, Grow a Garden, Brawl Stars) : un **rail d'icônes** sur un bord, peu de boutons, le reste regroupé.
(Connaissance générale ; Brawl Stars/Clash Royale : barre d'onglets en bas avec 5 onglets max.)

- **Max 6 boutons visibles** sur le rail (bord gauche, centré verticalement, hors coin joystick) : Pets · Œufs/Boutique · Objectifs · Maison · Combat · (Robux).
  Tout le reste (paramètres, codes, bestiaire, calendrier saisonnier, crédits) dans un 7e bouton « Plus » ou à l'intérieur des écrans ci-dessus.
- Bouton = icône 56 px + libellé 1 mot ≤ 10 caractères en 13-14 px **sous** l'icône. Pas de phrase.
- Badge pastille rouge (16 px, chiffre ≤ 9 sinon « 9+ ») seulement quand une action est disponible (récompense à récupérer). Max 2 badges simultanés.
- Ordre par fréquence d'usage : Pets en haut ; Robux en bas (ou en haut à part, voir ci-dessous).
- Écrans à onglets : **≤ 4 onglets** par écran, grilles de cartes 3-4 colonnes (bureau) / 3 (téléphone).

### Calendrier / missions très visuel
- Calendrier de connexion : **bande de 7 cases** (icône de la récompense 48 px, jour J en surbrillance, coche verte sur les jours pris, case 7 plus grande).
  Aucun paragraphe ; un seul bouton « Récupérer ».
- Missions : **3 missions quotidiennes** max affichées, chacune = icône + jauge (ex. 3/5) + icône de récompense. Texte ≤ 4 mots (« Éclore 5 œufs »).
- Un seul **objectif courant** affiché en HUD (haut-gauche sous la barre Roblox, ≤ 260×48 px) avec flèche/balise vers la cible pour la mission principale.

### Boutique Robux
- Visible en permanence : 1 bouton de couleur distincte (dorée/verte) sur le rail. Pas de pop-up d'offre **avant 10 min de jeu**,
  max **1 offre proposée spontanément par session**, jamais pendant une éclosion ou un combat.
- Dans la boutique : 3 à 6 produits par page, prix Robux toujours visible, aucun compte à rebours artificiel.
- Les passes doivent rester des conforts (vitesse d'éclosion, emplacement de plus), pas des murs de progression (cohérent avec la règle actuelle
  « débutant entre x6 et x12 du temps Robux », RYTHME_NOTES.md).

---

## 3. Combat façon Pokémon

Sources : connaissance générale de Pokémon Écarlate/Violet, Légendes Arceus (tour par tour, caméra fixe), Pokémon GO (tap simple) ; wiki CAPX sur l'UI de combat (source 9).

### 3.1 Disposition (écran 16:9)
- **Pet du joueur** : premier plan, **bas-gauche**, vu de 3/4 dos, occupe ≈ 25-30 % de la hauteur d'écran.
- **Pet adverse** : arrière-plan, **haut-droite**, de face 3/4, ≈ 18-22 % de la hauteur (plus loin = plus petit).
- Caméra fixe pendant le choix : derrière-épaule du pet joueur, décalée de 30-35° par rapport à l'axe entre les deux pets, hauteur ≈ 1,5× la taille du pet,
  `FieldOfView` 50-55. Distance entre les deux pets 14-18 studs. Pendant une attaque : coupe/tween 0,4 s vers l'attaquant, retour 0,3 s.
- Fond : arène simple (disque de 24-30 studs de diamètre), aucun texte de décor dans le champ.

### 3.2 Barres de PV
- Panneau adverse **haut-gauche**, panneau joueur **bas-droite au-dessus des boutons** (ou haut-droite sur téléphone si les boutons occupent le bas).
- Panneau : 300×64 px bureau / 200×48 px téléphone : nom (16-18 px), niveau (13 px), barre 8-10 px de haut, PV chiffrés seulement côté joueur.
- Couleurs : vert > 50 %, jaune 20-50 %, rouge < 20 %. La barre descend en **0,6 s** (avec une barre « fantôme » blanche qui suit 0,3 s après).
- Indicateur d'élément/type : 1 pastille 20 px à côté du nom. Efficacité : texte court 0,8 s (« Super efficace ! ») au-dessus de la cible.

### 3.3 Menu d'actions
- **Grille 2×2 de 4 boutons** bas-droite (hors coin saut : le personnage ne bouge pas en combat, on peut donc masquer les contrôles Roblox).
  Bouton 180×56 px bureau / 140×48 px téléphone ; couleur = type de l'attaque ; libellé ≤ 12 caractères + petite icône.
- Niveau 1 : « Attaquer » · « Pets » · « Objet » · « Fuir ». « Attaquer » ouvre les 4 capacités du pet (même grille, bouton retour 44 px).
- Une ligne de narration maximum (bas-gauche, ≤ 60 % largeur, 18 px), 1,0-1,2 s par ligne, tap pour accélérer.
- Rythme : animation d'attaque ≤ 1,5 s ; tour complet ≤ 4 s ; combat standard **60-120 s** ; timeout de choix 20 s (auto-attaque).
- Serveur autoritaire : le client envoie seulement l'indice d'action (1-4) ; dégâts et ordre calculés serveur (rappel pour `roblox-security-reviewer`).

### 3.4 Choix d'équipe avant combat
- Écran unique : en haut **3 emplacements** d'équipe (cartes 96 px), en dessous une grille de pets (4 colonnes, triée par puissance décroissante),
  filtre par type (≤ 5 pastilles), bouton **« Auto »** (meilleure équipe) et gros bouton **« Combattre »** 56 px bas-droite.
- Carte pet : portrait, niveau, pastille type, puissance (1 chiffre). Pas de statistiques détaillées sauf appui long.
- L'équipe choisie est mémorisée ; relancer un combat = 1 tap.

### 3.5 Tutoriel du premier combat (3 étapes, ≤ 60 s)
1. « Touche **Attaquer** » : seul ce bouton est actif, flèche animée dessus ; l'adversaire tombe à 50 %.
2. « Ce pet craint le **Feu** ! » : seule la capacité efficace est mise en valeur ; montre le texte « Super efficace ».
3. « Ton pet est fatigué : touche **Pets** pour changer » puis victoire garantie et récompense.
Une phrase de ≤ 8 mots par étape, pas de modal ; non rejouable automatiquement, accessible depuis « Plus ».

---

## 4. Éclosion : le pet est le héros

Références : Pet Simulator 99 (le pet sort de l'œuf face caméra puis rejoint le joueur, source 7), Pokémon GO (œuf qui tremble, flash blanc,
le Pokémon apparaît seul au centre, tap pour accélérer, source 10). Durées des jeux cités : estim. 2-4 s.

### 4.1 Séquence (fond assombri 50 %, HUD masqué sauf monnaie)
| Temps | Action |
|---|---|
| 0-0,6 s | Œuf au centre (≈ 30 % de hauteur d'écran), 2-3 tremblements |
| 0,6-0,75 s | Fissure + flash blanc bref (0,15 s, opacité ≤ 70 %) |
| 0,75-1,1 s | Pet apparaît au centre, échelle 0 → 1,08 → 1 (ressort léger) ; occupe **40-50 % de la hauteur d'écran** |
| 1,1-fin | Rotation lente 360° en 2,5 s (ou pose d'animation idle), halo doux derrière le pet teinté de la rareté |
| +0,2 s | **Nom du pet** sous le pet en 28-32 px (20-22 téléphone) ; **rareté en petit** : pastille 16 px colorée sous le nom |
| fin | Pet glisse vers le joueur/l'inventaire 0,4 s ; « Nouveau ! » pastille 14 px si première fois |

### 4.2 Durée totale par rareté (tap pour passer dès 1,0 s, toujours)
| Commun | Peu commun/Rare | Épique | Légendaire | Mythique et + |
|---|---|---|---|---|
| 2,0 s | 2,5 s | 3,0 s | 4,0 s | 5,0 s (max absolu 6 s) |

- La rareté se sent par : nombre de tremblements (2 → 4), couleur du halo, 1 son plus riche, durée. **Pas** par un texte géant.
- Éclosion multiple (×3, ×8) : grille de pets simultanés, 2,5 s total ; seul un Légendaire+ obtient sa séquence individuelle après la grille.
- Mode « éclosion rapide » (option/passe) : grille seule, 1,2 s.

### 4.3 Garder / supprimer
- **Garder** : pet centré et grand, nom lisible, halo de couleur, son, indication « Nouveau », fiche accessible d'un tap.
- **Supprimer** : texte plein écran « ÉPIQUE / LÉGENDAIRE », particules qui couvrent le pet (> 20 % de sa surface), secousse de caméra
  (tolérée 0,2 s au-delà du Légendaire seulement), rayons qui tournent en plein écran, annonce chat serveur pour tout sauf Mythique+.

---

## 5. Monde : hub lisible

### 5.1 Ce que font les références (estim. sauf mention)
- **Steal a Brainrot** : une seule allée centrale (tapis où défilent les unités) avec les bases alignées des deux côtés, boutiques collées
  à l'allée (source 11). Carte compacte, estim. 250-350 × 150-250 studs ; tout est visible depuis la base.
- **Grow a Garden** : une île, **4 parcelles** (6 auparavant), boutiques sur les côtés, hub d'événement au milieu (source 12). Estim. traversée < 20 s.
- **Bee Swarm** : zone de départ = ruches + 5 champs + boutiques groupés ; les zones avancées sont derrière des portes (source 13). Plus grand, mais progressif.
- **Pet Simulator 99** : zones linéaires successives, chacune petite (estim. 120-180 studs), avec 1 œuf/boutique par zone.
Conclusion : **la carte de départ tient sur un écran mental** ; les zones supplémentaires se débloquent, elles ne sont pas toutes ouvertes dès le début.

### 5.2 Règles de plan
- **Une place centrale compacte** : 60-80 studs de diamètre, dégagée au centre (rien sur le cercle intérieur de 30 studs sauf un point focal unique bas :
  fontaine/statue d'œuf ≤ 8 studs de haut).
- **3 à 5 zones** autour, chacune avec **un seul rôle** et un repère visuel de loin (couleur/toit) : Œufs, Bases des joueurs, Arène de combat,
  Marché, (Maison/quartier). Une zone sans action joueur = supprimée ou fusionnée.
- Distances cibles (marche à 16 studs/s) :

| Trajet | Distance | Temps |
|---|---|---|
| Apparition → boutique d'œufs | ≤ 50 studs | ≤ 3 s |
| Base du joueur → place centrale | ≤ 100 studs | ≤ 6 s |
| Base → base adverse la plus proche (vol) | 40-80 studs | 2,5-5 s |
| Place → zone la plus éloignée | ≤ 150 studs | ≤ 9-10 s |
| Diagonale totale de la carte jouable | ≤ 350 studs | ≤ 22 s |

- Carte jouable du hub : **≤ 300 × 300 studs** ; au-delà, mur naturel (falaise, eau, haie) et pas de terrain vide accessible.
- Ligne de vue : depuis la place, on voit l'entrée de chaque zone (pas d'obstacle > 10 studs de haut sur l'axe).

### 5.3 Chemins et matériaux
- **Un seul langage de chemin** dans tout le hub : par exemple pavés (`Enum.Material.Cobblestone` ou `Pavement`, une seule teinte) sur herbe (`Grass`).
  Largeur fixe : 10 studs pour l'axe principal, 6 studs pour les secondaires. Interdits : sable, terre et gravier mélangés au hasard.
- Combinaisons sans bord disgracieux : **Herbe + pavé/pierre** (contraste net, bordure de 0,5 stud plus foncée possible) ; **Herbe + gravier**
  uniquement en jardin. À éviter : sable contre pierre, terre contre gravier, 3 matériaux qui se touchent.
- Dalles en Part : épaisseur 0,4-1 stud, **posées affleurantes** (dessus 0,05-0,2 stud au-dessus du sol), jamais flottantes ; si le dessous peut se voir,
  même couleur sur tout le bloc (pas de face beige) ou dalle encastrée dans le terrain. Décalage ≥ 0,05 stud entre surfaces coplanaires (anti z-fighting).
- Palette : ≤ 6 couleurs de sol/structure pour tout le hub ; style Roblox de base conservé (SmoothPlastic, couleurs franches).

### 5.4 Signalétique et décor
- **1 panneau par zone**, à l'entrée, icône + 1 mot, lisible à 40 studs ; pas de panneaux dans la place centrale.
- Décor : **zéro objet sur les trajets** (rayon de 5 studs autour des chemins libre) ; lampadaires, drapeaux, bancs **en bordure** uniquement,
  densité ≤ 1 objet décoratif par 150 studs² de place, et chaque objet doit encadrer une entrée ou un point d'intérêt. Supprimer drapeaux rouges
  et lampadaires au milieu de la place.
- Performance : ≤ 2 000 parts visibles dans le hub (hors bases), streaming activé (cohérent avec `Culling.lua` existant).

---

## 6. Proportions des pets et maison

Personnage Roblox R15 standard ≈ 5 studs de haut (Rthro plus grand). Valeurs de référence : estimations à partir de gameplay (non publiées).

| Jeu | Pet normal | Grand pet |
|---|---|---|
| Pet Simulator 99 | estim. 35-50 % du personnage, flotte à hauteur de taille | « Huge » estim. 100-150 % |
| Adopt Me | bébé estim. 30-40 %, adulte 60-80 % | montures/grands pets ≈ 100 % |
| Pokémon (jeux 3D) | variable selon l'espèce, à l'échelle réelle | — |

**Règle Chipe-Œufs** (hauteur du pet / hauteur du personnage) :
Commun-Rare 35-45 % (≈ 2 studs) · Épique 45-55 % · Légendaire 55-70 % · Mythique et + 70-100 % (jamais > 120 %, sinon il masque le joueur).
En combat on peut agrandir ×1,5 (arène isolée). Pets suiveurs : max 3-4 visibles par joueur, distance 3-5 studs derrière.

**Intérieur de maison** :
- Séparer **pets d'ambiance** (2-4 pets choisis qui se promènent, animation idle, pas d'interaction obligatoire) et **zone des pets**
  (enclos/étagère où l'on gère l'équipe : 1 point d'interaction unique avec ProximityPrompt).
- Pièce principale ≥ 30 × 30 studs, plafond ≥ 14 studs (caméra non bloquée), ≤ 25 meubles, chemin libre de 6 studs de la porte à la zone des pets.

---

## 7. Économie et rythme

### 7.1 Jalons cibles (temps de jeu actif d'un nouveau joueur)
Les jeux de référence donnent la première récompense très vite puis étirent (connaissance générale ; Grow a Garden : graines de base
toujours en stock, boutique renouvelée toutes les ~5 min, source 12).

| Jalon | Cible | Remarque |
|---|---|---|
| Premier œuf acheté | 30-60 s | argent de départ suffisant pour 1 œuf commun |
| Première éclosion Rare | 5-10 min | |
| Premier Épique | 25-40 min | |
| Premier achat important (amélioration de maison / gros œuf) | 20-30 min | doit demander un vrai choix |
| Premier Légendaire | 3-6 h cumulées | |
| Fin d'une session type | 20-25 min avec 1 objectif atteint et le suivant visible | |

Le propriétaire trouve l'économie trop rapide : **mesurer** les jalons ci-dessus avec `tests/Economy.lua` et viser la fourchette basse,
puis ralentir surtout les 30 premières minutes (ce sont elles qui donnent l'impression de vitesse).

### 7.2 Rythme des gains
- Revenu passif par pet (pièces/s) **à récolter** en revenant à la base (comme Steal a Brainrot), plafonné à 10-15 min d'accumulation : pousse au retour.
- Coût d'un palier ≈ ×3 à ×5 du précédent, revenu ≈ ×2 à ×2,5 : chaque palier prend ~1,5× plus de temps que le précédent.
- Pas de pluie de pièces gratuites sur la carte (supprimer les coffres de pièces fixes). Gros gains = vol réussi, combat gagné, carte au trésor.
- Affichage : compteur qui s'incrémente en 0,4 s, jamais plus de 1 « +N » flottant à la fois.

### 7.3 Carte au trésor (remplace les coffres de pièces)
Principe (connaissance générale : objets cachés de Pokémon, cartes au trésor des jeux d'aventure ; on ne copie aucune interface) :
- **Obtention** : 1 carte toutes les **15 min de jeu actif** (max 4/jour gratuites), +1 par victoire de combat de rang ou vol réussi (plafond 6/jour).
  Max 1 carte active à la fois.
- **Lecture** : la carte montre un croquis du hub vu de dessus (8-12 cachettes prédéfinies, différentes de la position du joueur) avec un « X »
  dans une zone de **12-15 studs de rayon** ; pas de point exact. Indice chaud/froid : pastille qui pulse plus vite à moins de 30 studs.
- **Fouille** : maintenir 2 s sur la zone (ProximityPrompt ou bouton 64 px), petite animation de pelle, coffre qui sort de terre (0,8 s).
- **Récompense** : 3 à 6 min de revenu actuel du joueur en pièces (échelle automatique) ; 10 % de chance d'un œuf de rareté courante+1 ;
  2 % d'un objet cosmétique. Temps de trajet cible 15-40 s.
- **Serveur** : position de la cachette tirée et vérifiée côté serveur, distance joueur ≤ 15 studs vérifiée au moment de la fouille,
  limite journalière stockée en DataStore (rappel sécurité).

---

## 8. Tableau final : problème → règle → cible mesurable

| Problème constaté (Studio) | Règle de référence | Cible mesurable |
|---|---|---|
| Textes géants qui saturent l'écran | Échelle typo §1.1, MinTextSize/MaxTextSize | Aucun texte UI > 32 px (bureau) / 22 px (téléphone) ; aucun `TextScaled` sans contrainte |
| Bandeaux de zone envahissants | §1.3 | Hauteur ≤ 6 % écran, 2,0 s, 1 fois par zone et par session |
| Notifications empilées | §1.4 | 1 toast visible, file ≤ 3, 2,5 s |
| Menus trop chargés | §2 rail d'icônes | ≤ 6 boutons visibles + « Plus », ≤ 4 onglets par écran, ≤ 2 lignes de texte par modal |
| Calendrier/missions en paragraphes | §2 calendrier visuel | 7 cases icônes, 3 missions icône + jauge, ≤ 4 mots |
| Modals trop grands | §1.5 | ≤ 70 % × 80 % bureau, ≤ 92 % × 88 % téléphone, 1 modal à la fois |
| Boutons sous les pouces sur mobile | §1.2 zones réservées | 0 bouton dans les coins bas 150×150 px ; cibles ≥ 44 px, écart ≥ 8 px |
| Combat peu lisible | §3 disposition Pokémon | Pets bas-gauche / haut-droite, 2 panneaux PV, grille 2×2, combat 60-120 s |
| Pas de choix d'équipe clair | §3.4 | 1 écran, 3 emplacements, bouton Auto, relance en 1 tap |
| Premier combat déroutant | §3.5 | Tutoriel 3 étapes ≤ 60 s, ≤ 8 mots par étape |
| Éclosion centrée sur l'effet « épique » | §4 | Pet ≥ 40 % hauteur d'écran, nom 28-32 px, rareté pastille 16 px, aucun texte plein écran |
| Éclosion trop longue | §4.2 | 2,0 s (commun) à 5,0 s (mythique+), passable dès 1,0 s |
| Chemins terre/sable/pierre incohérents | §5.3 un seul langage | 1 matériau de chemin + herbe, largeurs 10/6 studs |
| Dalles avec dessous beige | §5.3 dalles affleurantes | 0 face de couleur différente visible ; dessus ≤ 0,2 stud au-dessus du sol |
| Lampadaires/drapeaux au milieu de la place | §5.4 | Cercle central de 30 studs vide sauf 1 point focal ; 0 objet à < 5 studs d'un chemin |
| Carte trop grande, zones inutiles | §5.1-5.2 | Hub ≤ 300×300 studs, 3-5 zones à rôle unique, place → zone la plus loin ≤ 10 s |
| Pets mal proportionnés | §6 | Commun 35-45 % du personnage, Mythique ≤ 100 % |
| Maison confuse | §6 maison | 2-4 pets d'ambiance + 1 zone de gestion, 6 studs de passage libre |
| Économie trop rapide | §7.1 jalons | 1er Rare 5-10 min, 1er Épique 25-40 min, 1er gros achat 20-30 min (mesuré par `tests/Economy.lua`) |
| Coffres de pièces sans intérêt | §7.3 carte au trésor | 1 carte / 15 min (max 4/j gratuites), trajet 15-40 s, gain 3-6 min de revenu |
| Boutique Robux agressive ou invisible | §2 Robux | 1 bouton permanent, 0 pop-up avant 10 min, ≤ 1 offre spontanée par session |

---

## Sources

1. Vizzbees, *Roblox GUI Size Guide 2026* : https://vizzbees.com/blog/roblox-gui-size-guide (cible 44 px, texte ≥ 14 px, barre haute ~36 px, coins mobiles).
2. Roblox Creator Hub, *Adaptive design guidelines* : https://create.roblox.com/docs/production/publishing/adaptive-design (principes, pas de chiffres) ;
   *ScreenInsets* : https://create.roblox.com/docs/reference/engine/enums/ScreenInsets ; *Position and size UI objects* (zones réservées mobiles) :
   https://create.roblox.com/docs/ui/position-and-size
3. DevForum Roblox, *Specific details about UI scaling best practices* : https://devforum.roblox.com/t/specific-details-about-ui-scaling-best-practices/3888004
   (UI en offset normalisé ~160 dpi, barre du haut 36 px, coût de TextScaled) ; *Designing UI - Tips and Best Practices* (staff Roblox) :
   https://devforum.roblox.com/t/designing-ui-tips-and-best-practices/3074034
4. Skill communautaire *roblox-ui-layout* (mesures en Device Simulator, presets et zones sûres, bouton saut ≈ 0,17 vh) :
   https://www.skillsdirectory.com/skills/rodesignerai-roblox-ui-layout (source secondaire, non officielle).
5. *rbx-ui-mobile* : https://github.com/blushneybusiness-glitch/roblox-omniskills/blob/main/skills/rbx-ui-mobile/SKILL.md (réserve 150×150 px bas-droite) ;
   GenGUI, *Roblox Mobile UI Guide* : https://getgengui.com/blog/roblox-mobile-ui-guide
6. Material Design, tailles de cible 7-10 mm : https://m3.material.io/foundations/designing/structure
7. DevForum, *How does Pet Simulator do it?* (le pet éclos apparaît puis s'approche de la caméra) : https://devforum.roblox.com/t/how-does-pet-simulator-do-it/2779392 ;
   Reddit r/PetSimulator99 sur l'animation des Huge : https://www.reddit.com/r/PetSimulator99/comments/199cujv/
8. Pet Simulator wiki, liste des œufs : https://pet-simulator.fandom.com/wiki/List_of_Eggs_(Pet_Simulator_99)
9. CAPX wiki, *Battle UI* (PV barre + chiffres, panneaux joueur/adversaire) : https://capx.fandom.com/wiki/Battle_UI
10. Aide officielle Pokémon GO, *Incubators & Hatching* (animation d'éclosion, tap pour accélérer, rareté par icônes) :
    https://niantic.helpshift.com/hc/en/6-pokemon-go/faq/2358-incubators-hatching-pokemon-eggs/
11. Sportskeeda, *Steal a Brainrot map guide* (tapis central, bases des deux côtés, boutiques à côté) : https://www.sportskeeda.com/roblox-news/steal-brainrot-map-guide
12. Grow a Garden wiki, *Map* (4 parcelles, boutiques sur les côtés, hub central, graines de base toujours en stock) : https://growagarden.fandom.com/wiki/Map
13. Bee Swarm Simulator wiki, *Starter Zone* (ruches + 5 champs + boutiques, zones derrière des portes) : https://beeswarmsimulatorwiki.com/wiki/starter-zone
14. Connaissance générale (non vérifiée en ligne pour ce document) : interface de combat de Pokémon Écarlate/Violet et Légendes Arceus, menus de
    Brawl Stars/Clash Royale, proportions des pets d'Adopt Me et Pet Simulator 99, dimensions des cartes, cadence des récompenses. Toutes les valeurs
    « estim. » en relèvent et doivent être recalées au playtest.
