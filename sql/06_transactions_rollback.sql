-- =====================================================
-- HydroCam - Script 06 bis : ROLLBACK d'une coupure (transaction T3 faite à la main)
-- Compte : hydrocam_admin (l'agent de facturation n'a pas le droit de modifier
-- un contrat directement : il ne peut le faire qu'à travers sp_traiter_impayes).
-- Les 3 écritures d'une coupure sont faites dans une transaction, puis annulées :
-- la base revient exactement à son état de départ.
-- =====================================================
USE hydrocam;

SET @c := (SELECT MIN(id_contrat) FROM contrat WHERE statut = 'ACTIF');
SELECT @c AS contrat_de_test,
       (SELECT statut FROM facture WHERE id_contrat = @c AND mois_facture = '2026-12-01') AS facture_dec_avant;

START TRANSACTION;
  UPDATE facture SET statut = 'IMPAYEE' WHERE id_contrat = @c AND mois_facture = '2026-12-01';
  INSERT INTO coupure (date_coupure, motif, id_contrat) VALUES ('2026-12-09', 'TEST ROLLBACK', @c);
  UPDATE contrat SET statut = 'SUSPENDU' WHERE id_contrat = @c;
  SELECT statut AS contrat_pendant_transaction FROM contrat WHERE id_contrat = @c;          -- SUSPENDU
ROLLBACK;

SELECT statut AS contrat_apres_rollback FROM contrat WHERE id_contrat = @c;                -- ACTIF
SELECT statut AS facture_dec_apres_rollback FROM facture
WHERE id_contrat = @c AND mois_facture = '2026-12-01';                                     -- inchangé
SELECT COUNT(*) AS coupures_de_test FROM coupure WHERE motif = 'TEST ROLLBACK';             -- 0
