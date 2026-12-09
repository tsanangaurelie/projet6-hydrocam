-- =====================================================
-- HydroCam - Script 08 : optimisation - 5 EXPLAIN avant / après
-- Pour chaque cas : le plan AVANT (EXPLAIN + EXPLAIN ANALYZE), l'action
-- (index ou réécriture), puis le plan APRÈS.
-- À lire : colonnes type (ALL = parcours complet, ref/range = index),
--          rows (lignes examinées), partitions, et le temps réel d'EXPLAIN ANALYZE.
-- =====================================================
USE hydrocam;

-- Petite procédure utilitaire : MySQL 8.0 ne connaît pas "DROP INDEX IF EXISTS".
-- Elle permet de relancer ce script (on repart toujours de la situation "avant").
DROP PROCEDURE IF EXISTS sp_supprimer_index;
DELIMITER $$
CREATE PROCEDURE sp_supprimer_index(IN p_table VARCHAR(64), IN p_index VARCHAR(64))
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.STATISTICS
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = p_table AND INDEX_NAME = p_index) THEN
    SET @sql = CONCAT('DROP INDEX ', p_index, ' ON ', p_table);
    PREPARE stmt FROM @sql;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
  END IF;
END$$
DELIMITER ;

CALL sp_supprimer_index('facture',  'idx_facture_statut_echeance');
CALL sp_supprimer_index('abonne',   'idx_abonne_nom_prenom');
CALL sp_supprimer_index('paiement', 'idx_paiement_date_mode');
CALL sp_supprimer_index('releve',   'idx_releve_releveur_mois');
ANALYZE TABLE facture, abonne, paiement, releve;

-- =====================================================
-- CAS 1 - Élagage de partitions (partition pruning) sur RELEVE
-- Question : combien de relevés en juin 2026 ?
-- =====================================================
-- AVANT : une fonction appliquée à la colonne empêche MySQL de choisir la partition
EXPLAIN SELECT COUNT(*) FROM releve
WHERE YEAR(mois_releve) = 2026 AND MONTH(mois_releve) = 6;
EXPLAIN ANALYZE SELECT COUNT(*) FROM releve
WHERE YEAR(mois_releve) = 2026 AND MONTH(mois_releve) = 6;

-- APRÈS : condition directe sur la colonne de partitionnement -> 1 seule partition lue
EXPLAIN SELECT COUNT(*) FROM releve
WHERE mois_releve = '2026-06-01';
EXPLAIN ANALYZE SELECT COUNT(*) FROM releve
WHERE mois_releve = '2026-06-01';

-- =====================================================
-- CAS 2 - Factures impayées échues (utilisé par sp_traiter_impayes et la relance)
-- =====================================================
EXPLAIN SELECT id_facture, id_contrat, montant_ttc FROM facture
WHERE statut = 'IMPAYEE' AND date_echeance < '2026-11-01';
EXPLAIN ANALYZE SELECT id_facture, id_contrat, montant_ttc FROM facture
WHERE statut = 'IMPAYEE' AND date_echeance < '2026-11-01';

CREATE INDEX idx_facture_statut_echeance ON facture (statut, date_echeance);

EXPLAIN SELECT id_facture, id_contrat, montant_ttc FROM facture
WHERE statut = 'IMPAYEE' AND date_echeance < '2026-11-01';
EXPLAIN ANALYZE SELECT id_facture, id_contrat, montant_ttc FROM facture
WHERE statut = 'IMPAYEE' AND date_echeance < '2026-11-01';

-- =====================================================
-- CAS 3 - Recherche d'un abonné par son nom au guichet
-- =====================================================
EXPLAIN SELECT id_abonne, numero_abonne, telephone FROM abonne
WHERE nom = 'Kamga' AND prenom = 'Paul';
EXPLAIN ANALYZE SELECT id_abonne, numero_abonne, telephone FROM abonne
WHERE nom = 'Kamga' AND prenom = 'Paul';

CREATE INDEX idx_abonne_nom_prenom ON abonne (nom, prenom);

EXPLAIN SELECT id_abonne, numero_abonne, telephone FROM abonne
WHERE nom = 'Kamga' AND prenom = 'Paul';
EXPLAIN ANALYZE SELECT id_abonne, numero_abonne, telephone FROM abonne
WHERE nom = 'Kamga' AND prenom = 'Paul';

-- =====================================================
-- CAS 4 - Encaissements d'un mois par mode de paiement (index couvrant)
-- =====================================================
EXPLAIN SELECT mode_paiement, SUM(montant) FROM paiement
WHERE date_paiement BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY mode_paiement;
EXPLAIN ANALYZE SELECT mode_paiement, SUM(montant) FROM paiement
WHERE date_paiement BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY mode_paiement;

-- index "couvrant" : il contient toutes les colonnes utiles, la table n'est pas lue
CREATE INDEX idx_paiement_date_mode ON paiement (date_paiement, mode_paiement, montant);

EXPLAIN SELECT mode_paiement, SUM(montant) FROM paiement
WHERE date_paiement BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY mode_paiement;
EXPLAIN ANALYZE SELECT mode_paiement, SUM(montant) FROM paiement
WHERE date_paiement BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY mode_paiement;

-- =====================================================
-- CAS 5 - Activité d'un releveur sur l'année 2026 (table partitionnée)
-- =====================================================
EXPLAIN SELECT mois_releve, COUNT(*) FROM releve
WHERE id_releveur = 15 AND mois_releve BETWEEN '2026-01-01' AND '2026-12-01'
GROUP BY mois_releve;
EXPLAIN ANALYZE SELECT mois_releve, COUNT(*) FROM releve
WHERE id_releveur = 15 AND mois_releve BETWEEN '2026-01-01' AND '2026-12-01'
GROUP BY mois_releve;

CREATE INDEX idx_releve_releveur_mois ON releve (id_releveur, mois_releve);

EXPLAIN SELECT mois_releve, COUNT(*) FROM releve
WHERE id_releveur = 15 AND mois_releve BETWEEN '2026-01-01' AND '2026-12-01'
GROUP BY mois_releve;
EXPLAIN ANALYZE SELECT mois_releve, COUNT(*) FROM releve
WHERE id_releveur = 15 AND mois_releve BETWEEN '2026-01-01' AND '2026-12-01'
GROUP BY mois_releve;
