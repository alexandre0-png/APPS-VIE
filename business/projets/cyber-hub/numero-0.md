# Le Pont-Levis — Numéro 0 (démo, non envoyé)

Rédigé le 19/12/2026 à partir de pages officielles lues ce jour-là. Date visée si envoi : mardi 22/12/2026. Relire les sources avant tout envoi : les alertes évoluent.
Note de méthode : le domaine du CERT-FR est passé à `cert.cyber.gouv.fr` (l'ancien `cert.ssi.gouv.fr` renvoie encore vers lui). Une page de liste de Cybermalveillance (`/actualites/`) répondait « 410 » : j'ai lu les articles par leur adresse directe.

## 1. Ce qui change cette semaine

**Boîtiers d'accès à distance : deux alertes du CERT-FR en 48 h**
- SonicWall SMA1000 (alerte du 18/12) : un attaquant non authentifié peut contourner l'authentification de l'API d'administration (modèles 6210, 7210, 8200v ; versions 12.4.x antérieures à 12.4.3-04052). L'éditeur signale des tentatives d'exploitation suspectées. Le CERT-FR recommande d'appliquer le correctif immédiatement, de limiter l'interface d'administration à des réseaux de confiance et de bloquer ou restreindre le SSH entrant. Il rappelle qu'une interface d'administration ne doit jamais être joignable depuis Internet.
  Source : https://cert.cyber.gouv.fr/alerte/CERTFR-2026-ALE-024/
- Cisco ASA / FTD (alerte du 17/12) : faille dans le serveur web du VPN, permettant à un attaquant non authentifié un déni de service ou une exécution de code en root. Concerné si une version vulnérable fait tourner un VPN d'accès distant IKEv2 avec services clients, ou un VPN SSL. Selon l'éditeur, exploitation active depuis novembre 2026 ; des correctifs existent depuis septembre 2026.
  Source : https://cert.cyber.gouv.fr/alerte/CERTFR-2026-ALE-023/
- Que faire (recommandation du Pont-Levis, à partir des alertes) : demandez à votre prestataire ou DSI : « Avons-nous un SonicWall SMA1000 ou un Cisco ASA/FTD ? Quelle version ? Est-il à jour ? Où est exposée l'administration ? » Une réponse « on ne sait pas » est déjà une information.

**Serveurs Windows / IIS : une faille signalée comme exploitée**
- Le CERT-FR (alerte mise à jour le 17/12) signale une faille Microsoft .NET / IIS (CVE-2026-142748) permettant l'exécution de code à distance sans authentification sur un serveur Windows faisant tourner ASP.NET. Des preuves de concept sont publiques et le CERT-FR observe des tentatives d'exploitation ; Microsoft confirme l'existence d'un ver qui l'exploite. Une seconde faille IIS (CVE-2026-105519) est activement exploitée et nécessite un redémarrage complet de Windows pour que le correctif s'applique.
  Source : https://cert.cyber.gouv.fr/alerte/CERTFR-2026-ALE-020/

**Le point hebdomadaire du CERT-FR (14/12)** liste d'autres failles exploitées : Exchange SE, Fortinet FortiManager/FortiAnalyzer, Cisco Secure Email Gateway, Ivanti vTM.
Source : https://cert.cyber.gouv.fr/actualite/CERTFR-2026-ACT-052/

**NIS2 : la loi Résilience est adoptée, pas encore promulguée**
- Le texte a été définitivement adopté par le Parlement le 15/12/2026 (Sénat : 342 voix pour, 1 contre, après l'accord de la commission mixte paritaire du 10/12 et le vote de l'Assemblée le 14/12). Au 19/12, je n'ai pas vu de promulgation : un recours au Conseil constitutionnel reste possible, sinon promulgation sous 15 jours. Les obligations ne s'appliquent qu'après les décrets d'application.
- Ordre de grandeur annoncé : d'environ 500 à près de 15 000 entités régulées, 18 secteurs au lieu de 6, amendes pouvant atteindre 10 M EUR ou 2 % du chiffre d'affaires mondial, contrôle par l'ANSSI, responsabilité possible des dirigeants.
  Sources : https://www.vie-publique.fr/loi/295752-projet-de-loi-resilience-infrastructures-critiques-cybersecurite ; https://www.senat.fr/leg/pjl26-189.html ; https://www.assemblee-nationale.fr/dyn/17/dossiers/DLR5L17N50731
- Sources secondaires (non officielles, à ne pas citer comme fait établi) : abakus-securite.fr (seuils d'effectifs 50 / 250 salariés) et mon-registre.fr (« au moins trois ans » avant conformité complète annoncée par l'ANSSI). À confirmer sur les textes.
- Utile dès maintenant : l'ANSSI a publié le ReCyF (référentiel de travail, depuis le 17/03/2026, non obligatoire par défaut, utilisable en cas de contrôle) : https://cyber.gouv.fr/la-directive-nis-2

## 2. À faire lundi
Listez vos équipements accessibles depuis Internet (VPN, passerelles, messagerie, serveurs web) et leurs versions. Les trois alertes ci-dessus portent sur ce type d'équipements.
Aide : Cybermalveillance a publié 7 conseils pour éviter les cyberescroqueries (9/11/2026) : https://www.cybermalveillance.gouv.fr/tous-nos-contenus/actualites/7-conseils-pour-eviter-les-cyberescroqueries

## 3. Le chiffre
Étude Cybermalveillance / AMF (24/11/2026) auprès de 2 830 communes de moins de 25 000 habitants : 59 % se sentent insuffisamment préparées ; 71 % ont un budget cyber inférieur à 1 000 EUR ; l'hameçonnage est la première cause d'attaque connue (38 %).
Source : https://www.cybermalveillance.gouv.fr/tous-nos-contenus/actualites/cp-etude-2026-cybersecurite-collectivites
(Un seul sondage, sur des communes : pas généralisable aux PME.)

## 4. Emplois cyber
Voir `offres-seed.md` : 3 offres à choisir parmi les offres vérifiées, au moment de l'envoi.

## Non vérifié / à faire avant un envoi réel
- Promulgation de la loi (Légifrance/JORF) ; correctifs et versions : relire les alertes du jour.
- Je n'ai pas ouvert le texte de la loi lui-même, seulement des synthèses officielles (vie-publique, Sénat, Assemblée).
- Contenu de CTI-010 (REACTIV) et CTI-008 non repris faute de chiffres lus.
