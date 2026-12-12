# Jeu 2 Rodéo : colère sans défaite et caméra stable (retours Studio v80)

Branche `claude/jeu2-colere-camera` (base `claude/jolly-cannon-w2wx5h`).

## 1. Colère pleine = secousse, la course continue
- `Rules.stepAnger` : à `AngerTime`, retourne `(0, true)` (secousse déclenchée, jauge à zéro). `Rules.TANTRUM_TIME = 1.2`, `Rules.stepTantrum`. `Rules.endReason(crashed)` : seule raison de fin = `Obstacle` (plus de `AnimalAngry`, retirée aussi de `RunSummary`).
- Serveur : `startTantrum` (événement client `Tantrum {Duration, Pos}`, attribut de monture `Tantrum`, état d'animation `buck`, compteur `run.Tantrums` transmis à `Progress.onRunEnd`). Pendant la secousse la jauge reste à zéro. Aucune fin, éjection, seconde chance ni pénalité. Un changement de monture ou une réapparition annule la secousse. Tutoriel, vol et boss : colère suspendue (inchangé). Lion « manger » : `angerAfterEat` repousse la prochaine secousse.
- Client : `RideAnim` (cabrage, ruades toutes les 0,3 s, tremblement 7 Hz sous enveloppe, une seule secousse par front montant) ; agitation de jauge haute = tremblement 6 Hz (l'ancien `sin(Phase*23)` montait à ~50 Hz, replié à 60 images/s). HUD : jauge à zéro, libellé « ÇA SECOUE ! » 1,2 s, éclat de cubes (`fx:Impact`), secousse de caméra 0,3 stud / 0,5 s amortie.
- Le serveur n'écrit plus de roulis de colère `sin(os.clock()*45)` sur la monture (sous-échantillonné par la réplication à 20 Hz).

## 2. Caméra qui tremble : cause et correctif
Cause (confiance élevée sur le mécanisme, mesurée en simulation, rendu jamais vu) : `CameraRig.step` dérivait la vitesse de la cible par **différence finie à chaque image** puis l'utilisait pour l'anticipation (0,22 s / 0,12 s) : la dérivée amplifie le bruit haute fréquence. Ce bruit venait de `RideSmooth` (vitesse estimée sur 2 paquets datés à leur **arrivée**, gigue ±20 ms sur 50 ms : chaque paquet déplaçait la cible extrapolée) et, plus faiblement, de la racine prise **après** les rotations cosmétiques de selle. Hypothèses écartées : ordre des pas (RideFX à Camera-2 puis caméra à Camera+1, déjà bon), `cameraSnap`/`HubCamera` (seulement aux transitions).

Correctif :
- `RideSmooth` : pente des moindres carrés sur 0,3 s, garde d'arrêt (pas de dépassement en fin de changement de couloir), `RideSmooth.offset` (médiane de 3 + lissage).
- `RideFX` : une seule pose lissée (racine). Monture = racine lissée + décalage serveur filtré : monture et cavalier d'un bloc. `RideFX.Focus` = cette pose sans cosmétique = cible caméra.
- `CameraStabilizer` (nouveau, pur) : ressort critiquement amorti à solution exacte (indépendant du dt, sans dépassement pour une cible fixe), anticipation tirée de la vitesse interne relissée et bornée, pas d'anticipation latérale. `CameraRig.step` l'utilise. Secousses volontaires (canon, colère) : sinusoïde amortie, jamais aléatoire.

Mesures (`tests/camerastab.luau`, 20 Hz, gigue, paquets en retard, doublons, dt irréguliers, 10 s) : RMS haute fréquence du point visé 1,35-1,56 stud avant contre 0,16-0,19 après ; accélération max ~15 000 contre ≤ 360 stud/s² ; jerk ÷ 100 ; dépassement en changement de couloir 1,48 stud avant, 0 après.

## Vérifié seulement par simulation ou bancs factices (jamais vu rendu)
- Ressenti caméra réel, ordre exact moteur/réplication Roblox, cadence réelle des paquets : simulation pure.
- Secousse de la monture (axes, amplitude visible, rigs `buck`), éclat de poussière, libellé HUD : bancs factices (`runtime.luau`), aucun rendu.
- Monture placée depuis la racine lissée : jamais vu en Studio (risque : décalage visible pendant la transition de monture si le serveur interpole la monture loin de la racine ; filtré par le décalage lissé).
