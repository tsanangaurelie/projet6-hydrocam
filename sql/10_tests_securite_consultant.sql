-- =====================================================
-- HydroCam - Test des droits : connecté en tant que CONSULTANT
-- Erreurs attendues (droits refusés) : exécuter avec --force
-- ou "Stop on error" désactivé dans Workbench.
-- =====================================================
USE hydrocam;
SELECT CURRENT_USER() AS compte, CURRENT_ROLE() AS role_actif;

-- autorisé : consulter la situation d'un abonné
SELECT a.numero_abonne, a.nom, f.mois_facture, f.montant_ttc, f.statut
FROM abonne a
JOIN contrat ct ON ct.id_abonne = a.id_abonne
JOIN facture f  ON f.id_contrat = ct.id_contrat
WHERE a.numero_abonne = 'AB000007'
ORDER BY f.mois_facture DESC
LIMIT 3;

-- refusé : modifier une facture (ERROR 1142 UPDATE command denied)
UPDATE facture SET statut = 'PAYEE' WHERE id_facture = 1;

-- refusé : lire les relevés (table non accordée au profil consultation)
SELECT COUNT(*) FROM releve;

-- refusé : lancer la facturation
CALL sp_facturer_mois('2026-12-01', 5000);
