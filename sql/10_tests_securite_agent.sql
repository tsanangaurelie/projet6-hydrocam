-- =====================================================
-- HydroCam - Test des droits : connecté en tant que AGENT_FACTURE
-- Erreurs attendues (droits refusés) : exécuter avec --force
-- ou "Stop on error" désactivé dans Workbench.
-- =====================================================
USE hydrocam;
SELECT CURRENT_USER() AS compte, CURRENT_ROLE() AS role_actif;

-- autorisé : lire toute la base
SELECT COUNT(*) AS nb_releves FROM releve;

-- autorisé : exécuter une procédure (relancer le contrôle des relevés de décembre)
CALL sp_detecter_anomalies('2026-12-01');

-- refusé : supprimer des paiements (ERROR 1142 DELETE command denied)
DELETE FROM paiement WHERE id_paiement = 1;

-- refusé : modifier le référentiel tarifaire
UPDATE tranche_tarif SET prix_m3 = 0 WHERE id_tranche = 1;

-- refusé : modifier la structure de la base
DROP TABLE journal_rejet;
