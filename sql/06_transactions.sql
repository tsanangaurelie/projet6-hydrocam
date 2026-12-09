-- =====================================================
-- HydroCam - Script 06 : les 3 transactions et leurs tests
-- Les transactions métier sont dans les procédures du script 04 :
--   T1  sp_facturer_mois        : 1 lot de facturation = 1 transaction (atomicité)
--   T2  sp_enregistrer_paiement : encaissement avec verrou FOR UPDATE (isolation)
--   T3  sp_traiter_impayes      : facture IMPAYEE + coupure + contrat SUSPENDU ensemble
-- Ce script montre leur comportement. Il contient des erreurs VOULUES :
-- dans Workbench, désactiver "Stop on error" ; en ligne de commande, utiliser --force.
-- Compte : agent_facture (profil facturation).
-- La concurrence (2 guichets en même temps) est dans 06_concurrence_session_A/B.sql.
-- =====================================================
USE hydrocam;

-- Facture de test : la dernière facture de décembre 2026 encore non payée
SET @f   := (SELECT MAX(id_facture) FROM facture WHERE mois_facture = '2026-12-01' AND statut = 'EMISE');
SET @ttc := (SELECT montant_ttc FROM facture WHERE id_facture = @f);
SELECT @f AS facture_de_test, @ttc AS montant_ttc;

-- ---------- T2-a : atomicité - un paiement refusé ne laisse aucune trace ----------
-- montant trop élevé -> SIGNAL dans la procédure -> ROLLBACK
CALL sp_enregistrer_paiement(@f, @ttc + 1000, 'ESPECES', CONCAT('TEST-TROP-', @f), '2026-12-09');
SELECT COUNT(*) AS paiements_apres_refus FROM paiement WHERE id_facture = @f;   -- 0

-- ---------- T2-b : paiement en deux fois ----------
CALL sp_enregistrer_paiement(@f, ROUND(@ttc / 2, 2), 'MOBILE_MONEY', CONCAT('TEST-1-', @f), '2026-12-09');
SELECT statut FROM facture WHERE id_facture = @f;                               -- PARTIELLE
CALL sp_enregistrer_paiement(@f, @ttc - ROUND(@ttc / 2, 2), 'MOBILE_MONEY', CONCAT('TEST-2-', @f), '2026-12-09');
SELECT statut FROM facture WHERE id_facture = @f;                               -- PAYEE

-- ---------- T2-c : une facture soldée ne peut plus être encaissée ----------
CALL sp_enregistrer_paiement(@f, 100, 'ESPECES', CONCAT('TEST-3-', @f), '2026-12-09');
SELECT id_paiement, montant, reference FROM paiement WHERE id_facture = @f;     -- 2 paiements seulement

-- ---------- Bilan des lots : aucun lot "à moitié" facturé ----------
-- Pour chaque lot, le compteur nb_factures est égal au nombre réel de factures du lot.
SELECT COUNT(*) AS lots_incoherents
FROM lot_facturation l
WHERE l.statut = 'TERMINE'
  AND l.nb_factures <> (SELECT COUNT(*) FROM facture f WHERE f.id_lot = l.id_lot);   -- 0
