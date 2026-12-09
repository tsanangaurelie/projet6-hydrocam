# HydroCam — Facturation eau et électricité (Projet 6)

Projet de bases de données relationnelles — Keyce, 2026.
SGBD : **MySQL 8.0** · Outils : MySQL Workbench, Looping (MCD).

## Contenu du dépôt

| Fichier | Rôle |
|---|---|
| `docs/MCD_HydroCam.loo` / `.png` | Modèle conceptuel (15 entités, 20 associations) |
| `sql/01_creation_tables.sql` | Création des 16 tables, contraintes, partitionnement de `releve`, triggers |
| `sql/02_insertion_donnees.sql` | Jeu de test : 42 000 abonnés/compteurs/contrats, ≈ 1 million de relevés sur 24 mois |
| `sql/03_securite.sql` | 2 profils (rôles) + 3 comptes, principe du moindre privilège |
| `sql/04_procedures.sql` | Procédures métier : anomalies, facturation par lots, paiement, impayés, rétablissement |
| `sql/05_simulation_2026.sql` | Rejoue l'année 2026 mois par mois avec les procédures |
| `sql/06_transactions.sql` | Tests des 3 transactions (atomicité, ROLLBACK, refus) |
| `sql/06_concurrence_session_A.sql` / `_B.sql` | Test de concurrence : 2 guichets encaissent la même facture |
| `sql/07_requetes.sql` | Les 15 requêtes métier |
| `sql/08_optimisation.sql` | 5 cas EXPLAIN / EXPLAIN ANALYZE avant / après |
| `sql/09_sauvegarde.ps1` | Sauvegarde complète (mysqldump) + empreinte SHA-256 |
| `sql/09_verification_restauration.sql` | Comparaison base d'origine / base restaurée |
| `sql/10_tests_securite_*.sql` | Vérification des droits de chaque profil |
| `docs/resultats/` | Sorties réelles de chaque script (preuves) |

## Ordre d'exécution

1. `01_creation_tables.sql` — compte **root** (crée la base et les triggers)
2. `02_insertion_donnees.sql` — root (≈ 2 min)
3. `03_securite.sql` — root, après avoir remplacé les `<MOT_DE_PASSE_...>`
4. `04_procedures.sql` — compte **hydrocam_admin**
5. `05_simulation_2026.sql` — hydrocam_admin (≈ 10 min)
6. `06_transactions.sql` puis `06_concurrence_session_A/B.sql` (en même temps, 2 connexions) — **agent_facture**, en mode `--force` ;
   `06_transactions_rollback.sql` — hydrocam_admin
7. `07_requetes.sql` — hydrocam_admin ou agent_facture
8. `08_optimisation.sql` — hydrocam_admin
9. `09_sauvegarde.ps1`, restauration dans `hydrocam_restore` (root), puis `09_verification_restauration.sql`
10. `10_tests_securite_consultant.sql` / `_agent.sql` — avec chaque compte, en mode `--force`

## Choix de conception

- **Partitionnement** de `releve` par mois (`RANGE COLUMNS(mois_releve)`, 25 partitions) : les traitements mensuels ne lisent qu'une partition.
  MySQL interdit les clés étrangères vers/depuis une table partitionnée : l'intégrité est assurée par les triggers `trg_releve_bi` et `trg_facture_bi`.
- **Facturation par lots** de 5 000 contrats : chaque lot est une transaction ; les contrats non facturables sont tracés dans `journal_rejet` avec leur motif, et une relance ne facture que les contrats restants (rattrapage).
- **Tarif par tranches** (association DETAILLER → table `ligne_facture`), grille 2025 puis 2026 (+5 %), TVA 19,25 %.
- **Contrôles en base** : `CHECK` (montants positifs, `ttc = ht + tva`, statuts autorisés, dates cohérentes), `UNIQUE` (une facture par contrat et par mois, un relevé par compteur et par mois).
- Les tables de référence (`agence` 10, `categorie_tarif` 4, `tranche_tarif` 24 lignes) ont volontairement moins de 100 lignes : leur contenu est fixé par l'organisation de l'entreprise.

## Résultats obtenus (09/12/2026, détail dans `docs/resultats/`)

**Volumes** : 1 007 958 relevés (24 mois) · 492 056 factures en 117 lots · 885 465 lignes de facture ·
451 223 paiements · 11 986 rejets journalisés · 2 697 coupures · 140 anomalies.

**Transactions** (`06_*.txt`) :
- paiement trop élevé → refusé, aucun paiement enregistré (ROLLBACK) ;
- paiement en 2 fois → PARTIELLE puis PAYEE ; 3e paiement refusé (facture soldée) ;
- coupure annulée par ROLLBACK → contrat, facture et table coupure inchangés ;
- 0 lot incohérent (nb_factures du lot = nombre réel de factures).

**Concurrence** : la session B a attendu 5,5 s le verrou posé par A (`SELECT ... FOR UPDATE`),
puis son paiement a été refusé : la facture n'est encaissée qu'une fois.

**Optimisation** (`08_optimisation.txt`, temps réels d'EXPLAIN ANALYZE) :

| Cas | Action | Avant | Après |
|---|---|---|---|
| 1. Relevés de juin 2026 | condition directe sur `mois_releve` (élagage : 25 → 1 partition) | 1 592 ms | 95 ms |
| 2. Factures impayées échues | index `(statut, date_echeance)` | 1 309 ms | 26 ms |
| 3. Abonné par nom et prénom | index `(nom, prenom)` | 173 ms | 1,5 ms |
| 4. Encaissements d'un mois par mode | index couvrant `(date_paiement, mode_paiement, montant)` | 1 649 ms | 118 ms |
| 5. Activité d'un releveur sur 2026 | index `(id_releveur, mois_releve)` | 724 ms | 3,9 ms |

**Sauvegarde / restauration** : sauvegarde de 153 Mo en 12 s (empreinte SHA-256 conservée), restauration
dans `hydrocam_restore` en 144 s. Les 16 tables ont le même nombre de lignes, les sommes de contrôle
(`CHECKSUM TABLE`) et le total facturé sont identiques, ainsi que les 8 procédures et les 25 partitions.
Les 2 triggers doivent être restaurés avec le compte root (un compte sans privilège SUPER ne peut pas
créer de trigger quand le journal binaire est actif).

**Sécurité** : le consultant lit les factures mais ne peut ni les modifier, ni lire les relevés, ni lancer
la facturation ; l'agent exécute les procédures mais ne peut ni supprimer un paiement, ni changer un tarif,
ni supprimer une table (erreurs 1142 / 1370 attendues).

## Déclaration d'usage de l'IA

Ce projet a été réalisé avec l'assistance de l'IA **Claude (Anthropic)**, utilisée pour :
la rédaction des documents de cadrage, la construction du MCD dans Looping, l'écriture
des scripts SQL (création, données de test, procédures, requêtes, optimisation, sécurité,
sauvegarde) et leur exécution de test. Le groupe a relu, exécuté et vérifié chaque script
et doit être en mesure d'en expliquer chaque ligne.
