-- =====================================================
-- HydroCam - Test de concurrence : SESSION A (guichet 1)
-- Lancer ce script, puis dans les 3 secondes 06_concurrence_session_B.sql
-- dans une AUTRE connexion (2e fenêtre Workbench ou 2e terminal).
-- A verrouille la facture, met 8 secondes à encaisser, puis valide.
-- =====================================================
USE hydrocam;
SELECT id_facture INTO @f
FROM facture
WHERE mois_facture = '2026-12-01' AND statut = 'EMISE'
ORDER BY id_facture DESC
LIMIT 1;
SELECT NOW(6) AS debut_session_A, @f AS facture;

START TRANSACTION;
-- verrou exclusif sur la ligne de la facture
SELECT id_facture, montant_ttc, statut FROM facture WHERE id_facture = @f FOR UPDATE;
-- le guichetier compte les billets...
DO SLEEP(8);
INSERT INTO paiement (date_paiement, montant, mode_paiement, reference, id_facture)
SELECT '2026-12-09', montant_ttc, 'ESPECES', CONCAT('CONC-A-', id_facture), id_facture
FROM facture WHERE id_facture = @f;
UPDATE facture SET statut = 'PAYEE' WHERE id_facture = @f;
COMMIT;

SELECT NOW(6) AS fin_session_A;
