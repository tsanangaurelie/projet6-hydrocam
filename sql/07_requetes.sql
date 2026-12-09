-- =====================================================
-- HydroCam - Script 07 : les 15 requêtes métier
-- Chaque requête répond à une question de gestion (cf. cahier des charges).
-- =====================================================
USE hydrocam;

-- R01. Consommation et chiffre d'affaires facturé par agence et par mois (1er trimestre 2026)
--      Jointure sur 5 tables + GROUP BY
SELECT ag.nom_agence,
       DATE_FORMAT(f.mois_facture, '%Y-%m') AS mois,
       COUNT(*)               AS nb_factures,
       SUM(f.consommation_m3) AS conso_m3,
       SUM(f.montant_ttc)     AS ca_ttc
FROM facture f
JOIN contrat  ct ON ct.id_contrat  = f.id_contrat
JOIN compteur c  ON c.id_compteur  = ct.id_compteur
JOIN tournee  t  ON t.id_tournee   = c.id_tournee
JOIN agence   ag ON ag.id_agence   = t.id_agence
WHERE f.mois_facture BETWEEN '2026-01-01' AND '2026-03-01'
GROUP BY ag.nom_agence, mois
ORDER BY ag.nom_agence, mois;

-- R02. Les 10 plus gros consommateurs de 2026 (ORDER BY + LIMIT)
SELECT a.numero_abonne, a.nom, a.prenom, cat.libelle AS categorie,
       SUM(f.consommation_m3) AS conso_2026_m3,
       SUM(f.montant_ttc)     AS facture_2026_ttc
FROM facture f
JOIN contrat ct          ON ct.id_contrat    = f.id_contrat
JOIN abonne a            ON a.id_abonne      = ct.id_abonne
JOIN categorie_tarif cat ON cat.id_categorie = a.id_categorie
WHERE f.mois_facture >= '2026-01-01'
GROUP BY a.id_abonne, a.numero_abonne, a.nom, a.prenom, cat.libelle
ORDER BY conso_2026_m3 DESC
LIMIT 10;

-- R03. Taux de recouvrement par mois de facturation (sous-requête dans le FROM + LEFT JOIN)
SELECT DATE_FORMAT(f.mois_facture, '%Y-%m') AS mois,
       SUM(f.montant_ttc)                 AS montant_facture,
       SUM(IFNULL(p.encaisse, 0))         AS montant_encaisse,
       ROUND(100 * SUM(IFNULL(p.encaisse, 0)) / SUM(f.montant_ttc), 1) AS taux_recouvrement_pct
FROM facture f
LEFT JOIN (SELECT id_facture, SUM(montant) AS encaisse
           FROM paiement GROUP BY id_facture) p ON p.id_facture = f.id_facture
GROUP BY mois
ORDER BY mois;

-- R04. Abonnés ayant au moins 2 factures impayées et leur dette (HAVING)
SELECT a.numero_abonne, a.nom, a.prenom, a.telephone,
       COUNT(*)                                  AS nb_impayees,
       SUM(f.montant_ttc - IFNULL(p.paye, 0))    AS reste_du
FROM facture f
JOIN contrat ct ON ct.id_contrat = f.id_contrat
JOIN abonne a   ON a.id_abonne   = ct.id_abonne
LEFT JOIN (SELECT id_facture, SUM(montant) AS paye
           FROM paiement GROUP BY id_facture) p ON p.id_facture = f.id_facture
WHERE f.statut = 'IMPAYEE'
GROUP BY a.id_abonne, a.numero_abonne, a.nom, a.prenom, a.telephone
HAVING COUNT(*) >= 2
ORDER BY reste_du DESC
LIMIT 15;

-- R05. Compteurs sans relevé en juin 2026, avec le releveur à relancer (NOT EXISTS)
SELECT c.numero_serie, t.code_tournee, rl.matricule, rl.nom AS releveur, rl.telephone
FROM compteur c
JOIN tournee  t  ON t.id_tournee   = c.id_tournee
JOIN releveur rl ON rl.id_releveur = t.id_releveur
WHERE NOT EXISTS (SELECT 1 FROM releve r
                  WHERE r.id_compteur = c.id_compteur
                    AND r.mois_releve = '2026-06-01')
ORDER BY c.numero_serie
LIMIT 15;

-- R06. Tableau de bord des anomalies par mois et par type (tableau croisé avec SUM(condition))
SELECT DATE_FORMAT(mois, '%Y-%m')               AS mois,
       SUM(type_anomalie = 'INDEX_DECROISSANT') AS index_decroissant,
       SUM(type_anomalie = 'CONSO_EXCESSIVE')   AS conso_excessive,
       SUM(type_anomalie = 'RELEVE_MANQUANT')   AS releve_manquant,
       SUM(statut = 'OUVERTE')                  AS encore_ouvertes,
       COUNT(*)                                 AS total
FROM anomalie
GROUP BY mois
ORDER BY mois;

-- R07. Consommation et facture moyennes par catégorie tarifaire en 2026 (AVG)
SELECT cat.libelle AS categorie,
       COUNT(*)                         AS nb_factures,
       ROUND(AVG(f.consommation_m3), 1) AS conso_moyenne_m3,
       ROUND(AVG(f.montant_ttc), 0)     AS facture_moyenne_ttc,
       MAX(f.montant_ttc)               AS facture_max_ttc
FROM facture f
JOIN contrat ct          ON ct.id_contrat    = f.id_contrat
JOIN abonne a            ON a.id_abonne      = ct.id_abonne
JOIN categorie_tarif cat ON cat.id_categorie = a.id_categorie
WHERE f.mois_facture >= '2026-01-01'
GROUP BY cat.libelle
ORDER BY conso_moyenne_m3 DESC;

-- R08. Historique d'un compteur (fuite de mars 2026) avec la consommation mensuelle
--      calculée par la fonction de fenêtre LAG
SELECT r.mois_releve,
       r.index_releve,
       r.index_releve - LAG(r.index_releve) OVER (ORDER BY r.mois_releve) AS conso_m3
FROM releve r
JOIN compteur c ON c.id_compteur = r.id_compteur
WHERE c.numero_serie = 'CPT-0001002'
  AND r.mois_releve BETWEEN '2025-10-01' AND '2026-06-01'
ORDER BY r.mois_releve;

-- R09. Classement des releveurs par nombre de relevés en 2026 (fonction de fenêtre RANK)
SELECT rl.matricule, rl.nom, rl.prenom, ag.nom_agence,
       COUNT(*) AS nb_releves_2026,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS rang
FROM releve r
JOIN releveur rl ON rl.id_releveur = r.id_releveur
JOIN agence ag   ON ag.id_agence   = rl.id_agence
WHERE r.mois_releve BETWEEN '2026-01-01' AND '2026-12-01'
GROUP BY rl.id_releveur, rl.matricule, rl.nom, rl.prenom, ag.nom_agence
ORDER BY rang, rl.matricule
LIMIT 10;

-- R10. Détail d'une facture par tranche (association DETAILLER) : abonné AB001002, mars 2026
SELECT a.numero_abonne, f.id_facture, f.mois_facture, f.consommation_m3,
       t.numero_tranche,
       CONCAT(t.borne_min, ' - ', IFNULL(t.borne_max, '...'), ' m3') AS tranche,
       lf.quantite_m3, lf.prix_unitaire, lf.montant,
       f.montant_ht, f.montant_tva, f.montant_ttc
FROM facture f
JOIN contrat ct         ON ct.id_contrat  = f.id_contrat
JOIN abonne a           ON a.id_abonne    = ct.id_abonne
JOIN ligne_facture lf   ON lf.id_facture  = f.id_facture
JOIN tranche_tarif t    ON t.id_tranche   = lf.id_tranche
WHERE a.numero_abonne = 'AB001002' AND f.mois_facture = '2026-03-01'
ORDER BY t.numero_tranche;

-- R11. Nombre de factures de novembre 2026 au-dessus de la moyenne de leur catégorie (CTE)
WITH moyenne AS (
  SELECT a.id_categorie, AVG(f.montant_ttc) AS moy
  FROM facture f
  JOIN contrat ct ON ct.id_contrat = f.id_contrat
  JOIN abonne a   ON a.id_abonne   = ct.id_abonne
  WHERE f.mois_facture = '2026-11-01'
  GROUP BY a.id_categorie
)
SELECT cat.libelle AS categorie, ROUND(m.moy, 0) AS moyenne_ttc,
       COUNT(*) AS nb_factures_au_dessus
FROM facture f
JOIN contrat ct          ON ct.id_contrat    = f.id_contrat
JOIN abonne a            ON a.id_abonne      = ct.id_abonne
JOIN moyenne m           ON m.id_categorie   = a.id_categorie
JOIN categorie_tarif cat ON cat.id_categorie = a.id_categorie
WHERE f.mois_facture = '2026-11-01'
  AND f.montant_ttc > m.moy
GROUP BY cat.libelle, m.moy
ORDER BY cat.libelle;

-- R12. Suivi des lots de facturation : taux de rejet et motifs (jointure + GROUP_CONCAT)
SELECT DATE_FORMAT(l.mois_facture, '%Y-%m') AS mois, l.numero_lot,
       l.nb_factures, l.nb_rejets,
       ROUND(100 * l.nb_rejets / (l.nb_factures + l.nb_rejets), 2) AS taux_rejet_pct,
       GROUP_CONCAT(DISTINCT j.motif ORDER BY j.motif SEPARATOR ', ') AS motifs
FROM lot_facturation l
JOIN journal_rejet j ON j.id_lot = l.id_lot
GROUP BY l.id_lot, l.mois_facture, l.numero_lot, l.nb_factures, l.nb_rejets
ORDER BY taux_rejet_pct DESC, mois, l.numero_lot
LIMIT 15;

-- R13. Contrats actuellement coupés et montant à régler pour être rétablis
SELECT ct.numero_contrat, a.nom, a.prenom, a.telephone,
       co.date_coupure, co.motif,
       SUM(f.montant_ttc - IFNULL(p.paye, 0)) AS montant_a_regler
FROM coupure co
JOIN contrat ct ON ct.id_contrat = co.id_contrat
JOIN abonne a   ON a.id_abonne   = ct.id_abonne
JOIN facture f  ON f.id_contrat  = ct.id_contrat AND f.statut = 'IMPAYEE'
LEFT JOIN (SELECT id_facture, SUM(montant) AS paye
           FROM paiement GROUP BY id_facture) p ON p.id_facture = f.id_facture
WHERE co.date_retablissement IS NULL
GROUP BY co.id_coupure, ct.numero_contrat, a.nom, a.prenom, a.telephone, co.date_coupure, co.motif
ORDER BY montant_a_regler DESC
LIMIT 15;

-- R14. Encaissements par mois et par mode de paiement (tableau croisé avec CASE)
SELECT DATE_FORMAT(date_paiement, '%Y-%m') AS mois,
       COUNT(*) AS nb_paiements,
       SUM(CASE WHEN mode_paiement = 'MOBILE_MONEY' THEN montant ELSE 0 END) AS mobile_money,
       SUM(CASE WHEN mode_paiement = 'ESPECES'      THEN montant ELSE 0 END) AS especes,
       SUM(CASE WHEN mode_paiement = 'VIREMENT'     THEN montant ELSE 0 END) AS virement,
       SUM(CASE WHEN mode_paiement = 'CHEQUE'       THEN montant ELSE 0 END) AS cheque,
       SUM(montant) AS total
FROM paiement
GROUP BY mois
ORDER BY mois;

-- R15. Part des "bons payeurs" (jamais d'impayé ni de paiement partiel) par agence
--      (sous-requête corrélée NOT EXISTS)
SELECT ag.nom_agence,
       COUNT(*) AS nb_contrats,
       SUM(NOT EXISTS (SELECT 1 FROM facture f
                       WHERE f.id_contrat = ct.id_contrat
                         AND f.statut IN ('IMPAYEE', 'PARTIELLE'))) AS bons_payeurs,
       ROUND(100 * SUM(NOT EXISTS (SELECT 1 FROM facture f
                                   WHERE f.id_contrat = ct.id_contrat
                                     AND f.statut IN ('IMPAYEE', 'PARTIELLE'))) / COUNT(*), 1) AS pct_bons_payeurs
FROM contrat ct
JOIN compteur c  ON c.id_compteur = ct.id_compteur
JOIN tournee  t  ON t.id_tournee  = c.id_tournee
JOIN agence   ag ON ag.id_agence  = t.id_agence
GROUP BY ag.nom_agence
ORDER BY pct_bons_payeurs DESC;
