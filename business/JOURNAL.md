# Journal de session (reprise sans perte)

Chaque session ajoute une entrée : date, ce qui a été fait, décisions, blocages, prochaine action. La première lecture d'une nouvelle session : `business/README.md`, `PROJETS.md`, les 3 dernières entrées ci-dessous.

## 2026-12-19 (lancement slots A et B)
- Slot A : scanner `projets/audit-accessibilite/` (test OK sur pages locales), `cibles.csv` (33 lignes, 27 URL retenues dans `urls.txt`), messages et offre dans `messages/`.
- Slot B : `projets/cyber-hub/` (positionnement, page d'inscription 0 défaut axe à 375 px, numéro 0 sourcé CERT-FR/ANSSI, 15 offres, juridique). Marché très encombré (cyber-securite.fr ~20 000 abonnés) : le différenciateur est une hypothèse.
- Limites : URL des cibles non vérifiées (réseau), tailles non issues des registres officiels, nom de marque non vérifié à l'INPI, juridique.md de mémoire.
- Prochaine action : l'utilisateur exécute `A-FAIRE-UTILISATEUR.md` (slot A d'abord).

## 2026-12-19 (analyses détaillées)
- 7 agents : 10 analyses + autres marchés + tendances, dans `recherches/analyses/` ; synthèse dans `00-SYNTHESE.md`.
- Décisions proposées (non validées par l'utilisateur) : slot A pré-audit accessibilité, slot B newsletter + job board d'une niche, slot C cohorte live si compétence.
- Limites : textes officiels non lus à la source, revenus = hypothèses, DNS bloqué pour plusieurs sites malgré l'autorisation (trustmrr, indiehackers, legifrance, service-public).
- Prochaine action : l'utilisateur choisit la niche du slot B et dit s'il a une compétence à enseigner ; puis construction du scanner (slot A).

## 2026-12-19 (idées)
- 4 lentilles de recherche lancées (écart US-FR, réglementation FR, plaintes réelles, coût IA) : fiches dans `recherches/idees-lentille-*.md`. 10 idées classées dans `idees/BACKLOG.md`.
- Limites : WebSearch seul (Firecrawl non appelé par les agents) ; trustmrr, Reddit, Indie Hackers, Capterra, sites officiels bloqués ; aucune citation primaire d'utilisateur trouvée ; tailles de métiers de mémoire ; textes de loi non relus à la source.
- Décision proposée : test n°1 = audit accessibilité EAA (coût ≈ 0, 2 semaines) ; repli = facture électronique artisans.
- Prochaine action : valider la décision avec l'utilisateur, puis écrire le scanner (Claude Code + axe-core/Playwright) et la liste des 50 sites.

## 2026-12-19 (suite)
- Utilisateur : France, étudiant. Recherche map-selling faite (2 rapports : `recherches/map-selling-saturation.md`, `recherches/map-selling-economie-legal.md`).
- Verdict : saturation ÉLEVÉE pour « sites vitrines en masse avec outil IA » ; MOYENNE à FAIBLE pour un récurrent (15-80 €/mois) sur un métier précis. WebSell introuvable ; aucune vente vérifiable dans les sources.
- Modèle (hypothèses) : 390 € + 19 €/mois ; ~600 e-mails ou 60-150 contacts joints pour 3 clients ; ~750-900 € net.
- Limite : cnil.fr, service-public.fr, Reddit, Indie Hackers bloqués ; légal à confiance moyenne (téléphone B2B après la loi 2025-594 : non tranché).
- Prochaine action : décider métier + ville test, puis `lead-prospector` (sélection manuelle/Sirene, pas de scraping Google Maps).

## 2026-12-19
- 6 agents business créés (transcription, recherche, évaluation, prospection, site, rédaction) + skill-scout.
- 11 vidéos transcrites et triées (`videos/TRI.md`). Piste retenue : map-selling.
- Hôtes réseau autorisés : youtube, huggingface (3 hôtes). YouTube bloque quand même les IP de datacenter.
- Prochaine action : lancer `market-researcher` sur map-selling (marché US/FR, prix, saturation), puis `lead-prospector` sur 1 ville test.
