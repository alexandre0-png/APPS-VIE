# Jeu 2 Rodéo : écran de chargement (2026-12-17)

Demande de l’utilisateur : un menu de **chargement** propre au jeu (identité du rodéo, vraie barre de progression, conseils, fondu de sortie). Branche `chargement` (base 1abc0eb). Tests : `tests/chargement.luau` (2 506 contrôles). **Rien n’a été vu dans Studio** : tout est vérifié sous Lune, le script réel tournant sur de faux services.

## Architecture

| Fichier | Rôle |
|---|---|
| `src/ReplicatedFirst/Loading.client.lua` | Script **mince** (26 locales racine) : `RemoveDefaultLoadingScreen` en première ligne utile, pose les Instances, lance `ContentProvider:PreloadAsync`, lit le signal « prêt », fondu puis destruction. |
| `src/ReplicatedStorage/WildRush/LoadingPlan.lua` | Logique **pure** : étapes pondérées, progression monotone, délais, décision de sortie, conseils, mise en page, couleurs (jetons du `Theme`). |
| `Strings.LoadingTips` | 16 conseils, certains par support (PC / tactile / manette). |
| `default.project.json` | Nouveau mapping `ReplicatedFirst` → `src/ReplicatedFirst`. |
| `WildRushClient.client.lua` | +1 bloc (aucune nouvelle locale racine, client toujours à 95/170) : pose l’attribut `WildRushReady` sur `Players.LocalPlayer`. |

## Étapes et pondérations

Toutes partent en même temps (chaque préchargement dans son `task.spawn`, sous `pcall`). L’ordre sert au libellé affiché (première étape non finie).

| # | Étape | Contenu | Poids | Délai propre | Libellé |
|---|---|---|---|---|---|
| 1 | Logo | `logo_wild_rush` (+ `banniere_evenement` en qualité haute) | 1 | 6 s | Peinture du logo… |
| 2 | Fonts | étiquettes cachées en FredokaOne et GothamBold (`Theme.Font`) | 1 | 6 s | Préparation des textes… |
| 3 | Icons | 12 icônes du hub (pièce, carte, missions, album, boutique, zoo, coffre, étoile, cadenas, croix, coche, patte) + vignettes d’espèces affichées | 2 | 8 s | Rassemblement des animaux… |
| 4 | Models | bateau étape 1, buffle, zèbre ; + enclos de savane et canon en qualité haute | 3 (2 en qualité basse) | 10 s | Préparation du bateau… |
| 5 | Game | `game:IsLoaded()` | 1 | 12 s | Ouverture du ranch… |
| 6 | Data | attribut `WildRushReady` (données du joueur reçues) | 3 | 15 s | Récupération de ton zoo… |

- **Qualité basse** (`DeviceProfile` : téléphone, tablette) : 3 modèles au lieu de 5, 4 vignettes au lieu de 8, pas de bannière. Total préchargé : 22 éléments (dont 2 polices) contre 29 sur PC.
- **Progression** = somme (poids × part finie) / somme des poids. Une étape de préchargement avance par asset (rappel de `PreloadAsync`, plafonné à 99 % tant qu’elle n’est pas finie). La valeur affichée ne recule jamais (`max`), est lissée (tween 0,25 s) et le pourcentage est arrondi vers le bas (100 % seulement quand tout est fini). Une étape qui dépasse son délai finit en « timeout » : la barre n’est jamais bloquée et atteint 100 % au plus tard à 15 s.

## Signal de fin

- **« Prêt »** : `WildRushClient` reçoit le premier événement `Update` « Loaded » (profil chargé par le serveur, envoyé après l’entrée au hub) ou « Progress » (vue de progression), et pose `Players.LocalPlayer:SetAttribute("WildRushReady", true)` une seule fois, sous `pcall`. Aucun RemoteEvent nouveau, aucun coût réseau (attribut local au client).
- **Sortie normale** (« ready ») : toutes les étapes finies **et** au moins 1 s d’affichage (pas de clignotement).
- **Sortie forcée** (« forced ») : 15 s, même si rien n’est prêt.
- **Fondu** 0,5 s : tous les objets passent `Active = false` dès le début du fondu, puis `ScreenGui:Destroy()` ; les connexions (Heartbeat des vignettes, taille de l’écran, changement de support) sont coupées. Un filet détruit l’écran à 18 s quoi qu’il arrive ; une erreur du script le détruit immédiatement.
- **Modules absents** (ReplicatedStorage pas encore répliqué au-delà de 10 s) : fond uni, sortie aux données ou à 15 s.

## Identité visuelle

- Ciel en dégradé chaud (Orange → jaune du trajet), soleil couleur pièces, falaises de la Savane (ocre, brique), silhouette du bateau (coque, mât, voile, fanion), sol ocre, herbe olive, clôture de ranch (poteaux et lisses en bois). Tout en Frames, en proportions de l’écran.
- Logo `logo_wild_rush` : affiché seulement quand `PreloadAsync` le rapporte en `Success` ; sinon repli texte « WILD RUSH » (FredokaOne, jaune pièces, contour sombre).
- Bande de vignettes d’animaux (`UIImages.Species` : buffle, zèbre d’abord, puis éléphant, girafe, lion, rhinocéros, hippopotame, autruche) qui défilent lentement et rebondissent.
- Panneau en planches (bois de `Theme.Buttons.Back`) : état et pourcentage, barre verte « Jouer », conseil.
- ScreenGui dédié `WildRushLoading` : `DisplayOrder = 1000`, `ResetOnSpawn = false`, `IgnoreGuiInset = true`, `ZIndexBehavior = Sibling` (pas de Global).

## Conseils

16 conseils (`Strings.LoadingTips`), ≤ 70 caractères, tutoiement, typographie française, vocabulaire du glossaire (saute pour attraper, reste en selle pour capturer, une variante compte comme une espèce, habitats…). Rotation toutes les 3,5 s, paquet mélangé : chaque conseil sort une fois par tour, jamais deux fois de suite. Variantes par support (bascule à chaud sur `LastInputTypeChanged`) :

| Conseil | PC | Tactile | Manette |
|---|---|---|---|
| Sauter | Appuie sur Espace… | Glisse vers le haut… | Appuie sur A… |
| Plonger | En l’air, appuie sur Espace… | En l’air, touche l’écran… | En l’air, appuie sur X… |
| Habitats | Clique sur un habitat… | Touche un habitat… | Choisis un habitat et appuie sur A… |
| Esquiver | A / D ou les flèches… | Glisse à gauche ou à droite… | Stick ou croix… |

Écart assumé avec le cahier : sur tactile, le saut est un **glissé vers le haut** (contrôle réel, `TouchGesture`), pas « touche l’écran » ; « touche l’écran » sert au plongeon en l’air.

## Mise en page (`LoadingPlan.layout`)

Zone sûre = insets Roblox (barre du haut, `IgnoreGuiInset`) + marge TV 5 % par bord sur console. De bas en haut : conseil (autant de lignes que le plus long conseil en demande), barre, état ; puis logo (2:1) et bande de vignettes dans la place restante. Textes ≥ 16 px (18 px console). Vérifié sans débordement ni chevauchement sur 360x640, 390x844, 844x390, 768x1024, 1920x1080, console 1920x1080, 1366x768 et 640x360.

## Diagnostic (drapeau `Launch.DIAGNOSTICS`)

Une ligne par étape et une ligne de sortie, jamais plus (7 lignes au total) :
`[Loading] t=0.02 step=Logo ok`, `[Loading] t=8.00 step=Icons timeout`, `[Loading] t=1.00 step=exit ready`.

## Tests

`tests/chargement.luau` :
- **Pur** : étapes et poids, listes allégées, progression monotone de 0 à 1 (60 ordres aléatoires, partiels qui ne reculent pas, statut ok/timeout/fail), jamais bloquée (aucune étape ne finit : tout en timeout, barre pleine, sortie forcée à 15 s), affichage minimal, pourcentages, conseils (nombre, longueur, typographie, glossaire, tutoiement, rien d’un autre appareil, vocabulaire demandé), rotation sur 960 tirages, mise en page sur 8 écrans.
- **Script réel** sur faux services (horloge virtuelle, vrais Instances Lune) : chargement rapide (sortie vers 1 s, plus rien d’Active dès la sortie, ScreenGui détruit, PlayerGui vide, connexions coupées, script terminé), chargement bloqué (sortie forcée à 15 s, une ligne timeout par étape), PreloadAsync en erreur (logo en repli texte), données lentes, rotation dans le script, téléphone (liste allégée, conseils tactiles), console (textes ≥ 18 px, zone sûre), modules absents.
- **Câblage** : mapping Rojo, `RemoveDefaultLoadingScreen` avant toute attente, chaque `WaitForChild` avec délai, aucun RemoteEvent, pas de ZIndex Global, signal posé par le client.

Tests existants adaptés : `clientlocals.luau` vérifie en plus que le script de chargement reste mince (≤ 40 locales racine). Rien n’a été retiré ni affaibli. `ecritures.luau` analyse automatiquement les nouvelles chaînes (passe à 551 contrôles).

## Limites et à confirmer dans Studio

- **PreloadAsync sur des ids de modèles** (bateau, animaux, enclos, canon) : un id de modèle n’est pas une image ni un maillage ; Roblox peut le rapporter en échec rapidement. L’étape se termine quand même (« ok » si l’appel revient), mais elle ne garantit pas que les maillages du bateau sont déjà en cache. À mesurer ; sinon, précharger les Instances répliquées du bateau.
- **Polices** : le préchargement passe par des étiquettes invisibles ; vérifier que FredokaOne et GothamBold sont bien rendues sans saut de police au premier affichage.
- **Durées réelles** (téléphone, console) et ressenti de la sortie à 1 s minimum.
- **Ordre de réplication** : en ReplicatedFirst, `ReplicatedStorage.WildRush` peut arriver après le premier affichage ; le fond uni orange couvre ce moment. Vérifier qu’aucun écran gris de Roblox n’apparaît.
- Rendu du décor (proportions du bateau et des falaises sur écran très large), lisibilité du conseil sur le bois, marge TV.
- Comportement si le joueur réapparaît pendant le chargement (`ResetOnSpawn = false` : l’écran reste jusqu’à sa sortie).
