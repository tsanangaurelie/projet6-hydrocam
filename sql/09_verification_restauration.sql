-- =====================================================
-- HydroCam - Script 09 bis : vérification de la restauration
-- Compare la base d'origine (hydrocam) et la copie restaurée (hydrocam_restore).
-- Résultat attendu : mêmes nombres de lignes, mêmes sommes de contrôle,
-- mêmes procédures et triggers.
-- =====================================================

-- 1. Nombre de lignes, table par table
SELECT 'agence' AS table_name, (SELECT COUNT(*) FROM hydrocam.agence) AS origine, (SELECT COUNT(*) FROM hydrocam_restore.agence) AS restauree
UNION ALL SELECT 'releveur',        (SELECT COUNT(*) FROM hydrocam.releveur),        (SELECT COUNT(*) FROM hydrocam_restore.releveur)
UNION ALL SELECT 'tournee',         (SELECT COUNT(*) FROM hydrocam.tournee),         (SELECT COUNT(*) FROM hydrocam_restore.tournee)
UNION ALL SELECT 'categorie_tarif', (SELECT COUNT(*) FROM hydrocam.categorie_tarif), (SELECT COUNT(*) FROM hydrocam_restore.categorie_tarif)
UNION ALL SELECT 'tranche_tarif',   (SELECT COUNT(*) FROM hydrocam.tranche_tarif),   (SELECT COUNT(*) FROM hydrocam_restore.tranche_tarif)
UNION ALL SELECT 'abonne',          (SELECT COUNT(*) FROM hydrocam.abonne),          (SELECT COUNT(*) FROM hydrocam_restore.abonne)
UNION ALL SELECT 'compteur',        (SELECT COUNT(*) FROM hydrocam.compteur),        (SELECT COUNT(*) FROM hydrocam_restore.compteur)
UNION ALL SELECT 'contrat',         (SELECT COUNT(*) FROM hydrocam.contrat),         (SELECT COUNT(*) FROM hydrocam_restore.contrat)
UNION ALL SELECT 'releve',          (SELECT COUNT(*) FROM hydrocam.releve),          (SELECT COUNT(*) FROM hydrocam_restore.releve)
UNION ALL SELECT 'anomalie',        (SELECT COUNT(*) FROM hydrocam.anomalie),        (SELECT COUNT(*) FROM hydrocam_restore.anomalie)
UNION ALL SELECT 'lot_facturation', (SELECT COUNT(*) FROM hydrocam.lot_facturation), (SELECT COUNT(*) FROM hydrocam_restore.lot_facturation)
UNION ALL SELECT 'facture',         (SELECT COUNT(*) FROM hydrocam.facture),         (SELECT COUNT(*) FROM hydrocam_restore.facture)
UNION ALL SELECT 'ligne_facture',   (SELECT COUNT(*) FROM hydrocam.ligne_facture),   (SELECT COUNT(*) FROM hydrocam_restore.ligne_facture)
UNION ALL SELECT 'journal_rejet',   (SELECT COUNT(*) FROM hydrocam.journal_rejet),   (SELECT COUNT(*) FROM hydrocam_restore.journal_rejet)
UNION ALL SELECT 'paiement',        (SELECT COUNT(*) FROM hydrocam.paiement),        (SELECT COUNT(*) FROM hydrocam_restore.paiement)
UNION ALL SELECT 'coupure',         (SELECT COUNT(*) FROM hydrocam.coupure),         (SELECT COUNT(*) FROM hydrocam_restore.coupure);

-- 2. Sommes de contrôle du contenu des tables principales
CHECKSUM TABLE hydrocam.facture,  hydrocam_restore.facture,
               hydrocam.paiement, hydrocam_restore.paiement,
               hydrocam.contrat,  hydrocam_restore.contrat;

-- 3. Totaux financiers
SELECT 'origine' AS base, SUM(montant_ttc) AS total_facture FROM hydrocam.facture
UNION ALL SELECT 'restauree', SUM(montant_ttc) FROM hydrocam_restore.facture;

-- 4. Procédures, triggers et partitions
SELECT ROUTINE_SCHEMA AS base, COUNT(*) AS nb_procedures
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA IN ('hydrocam', 'hydrocam_restore') GROUP BY ROUTINE_SCHEMA;

SELECT TRIGGER_SCHEMA AS base, COUNT(*) AS nb_triggers
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA IN ('hydrocam', 'hydrocam_restore') GROUP BY TRIGGER_SCHEMA;

SELECT TABLE_SCHEMA AS base, COUNT(*) AS nb_partitions_releve
FROM information_schema.PARTITIONS
WHERE TABLE_NAME = 'releve' AND TABLE_SCHEMA IN ('hydrocam', 'hydrocam_restore')
GROUP BY TABLE_SCHEMA;
