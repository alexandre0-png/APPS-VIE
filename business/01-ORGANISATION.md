# Organisation et infrastructure (audit du 2026-12-22)

## Ce qui est réellement disponible dans cet environnement
| Besoin | Disponible | Limite |
|---|---|---|
| Agents parallèles | Sous-agents natifs (testés : 5 lancés en parallèle) | Vivent le temps de la session ; consomment le quota du compte |
| Recherche web | Recherche et lecture de pages | Une page peut bloquer les robots |
| Relances programmées | Tâches planifiées natives (équivalent cron) | Chaque exécution consomme du quota |
| Mémoire partagée | Ce dépôt Git, dossier `business/` | Il faut committer et pousser |
| Connecteurs | Gmail, Asana, Canva, Picsart, Shopify, Apollo, Firecrawl, Google Slides, Granola | Aucun envoi, publication ou achat sans accord |

## Outils externes : décision
| Outil | Coût indicatif (sources tierces, à confirmer sur le site officiel) | Décision |
|---|---|---|
| n8n Cloud | environ 20 €/mois annuel, 2 500 exécutions ([source](https://www.jetadmin.io/blog/n8n-pricing/)) | Reporté |
| Make | offre gratuite 1 000 crédits/mois, Core autour de 9 à 12 $ ([source](https://www.make.com/en/pricing)) | Reporté |
| CrewAI | open source ; offre hébergée gratuite limitée ([source](https://costbench.com/compare/crewai-enterprise-vs-langgraph-platform/)) ; appels LLM à payer | Écarté |
| LangGraph | bibliothèque gratuite (MIT) ; LangSmith Plus 39 $/siège ([source](https://www.truefoundry.com/blog/langgraph-pricing)) ; appels LLM à payer | Écarté |

Raison : tant qu'aucun client n'existe, il n'y a aucun flux à automatiser. Les agents natifs et les tâches planifiées couvrent la recherche.
Déclencheur de réexamen : un flux de production répété chaque semaine pour des clients payants (n8n en premier choix).

**Budget technologique minimal actuel : 0 € en plus de l'abonnement existant.** Plafond proposé pour le premier test commercial : 150 € (nom de domaine, encaissement, éventuels frais de test), à autoriser.

## Équipe (8 rôles, un agent n'existe que s'il apporte une compétence distincte)
| Rôle | Mission | Quand |
|---|---|---|
| CEO (session principale) | arbitre, note, décide, tient le tableau de bord | toujours |
| Réglementaire | obligations qui créent des achats | exploration |
| Services B2B et local | problèmes payés, offres productisées | exploration |
| Digital et SaaS | logiciels et places de marché | exploration |
| Commerce physique | produits, marges, douanes | exploration |
| International | transpositions | exploration |
| Auditeur critique | démolit les finalistes, vérifie les sources | après sélection |
| Vente et création | offre, page, messages, visuels | après GO test |

## Règles de décision
1. Une opportunité n'est « validée » qu'avec de l'argent encaissé ou un engagement écrit de payer.
2. Critère d'arrêt défini avant chaque test ; on l'applique.
3. Suivre pour chaque test : bénéfice, heures passées, bénéfice par heure.
4. Aucune dépense, publication ni prise de contact sans accord du propriétaire.
