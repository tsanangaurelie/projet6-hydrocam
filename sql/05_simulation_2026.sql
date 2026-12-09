-- =====================================================
-- HydroCam - Script 05 : simulation de l'activité de l'année 2026
-- Rejoue, mois par mois, le cycle réel de l'entreprise avec les procédures métier :
--   relevés -> détection des anomalies -> facturation par lots -> paiements
--   -> traitement des impayés (coupures) -> rétablissements
-- Les relevés 2025 servent d'historique : on y lance seulement la détection d'anomalies.
-- Les comportements de paiement sont SIMULÉS (jeu de test) :
--   - la plupart des abonnés paient leur facture entre 0 et 24 jours après l'émission ;
--   - 1 facture sur 37 n'est payée qu'à moitié ;
--   - contrats n° ...07 (1 %) : ne paient plus rien à partir de juillet 2026 ;
--   - contrats n° ...57 (1 %) : ne paient pas juillet-septembre, puis soldent le 05/11/2026.
-- Date du jour de la simulation : 09/12/2026 (aucun paiement après cette date).
-- Durée : quelques minutes. À exécuter avec le compte hydrocam_admin.
-- =====================================================
USE hydrocam;
SET SQL_SAFE_UPDATES = 0;

DROP PROCEDURE IF EXISTS sp_simuler_paiements;
DROP PROCEDURE IF EXISTS sp_simulation;

DELIMITER $$

-- Paiements simulés des factures d'un mois
CREATE PROCEDURE sp_simuler_paiements(IN p_mois DATE, IN p_aujourdhui DATE)
BEGIN
  INSERT INTO paiement (date_paiement, montant, mode_paiement, reference, id_facture)
  SELECT f.date_emission + INTERVAL (f.id_facture % 25) DAY,
         IF(f.id_facture % 37 = 0, ROUND(f.montant_ttc / 2, 2), f.montant_ttc),
         ELT(1 + f.id_facture % 5, 'MOBILE_MONEY', 'ESPECES', 'MOBILE_MONEY', 'VIREMENT', 'CHEQUE'),
         CONCAT('PAY-', f.id_facture, '-1'),
         f.id_facture
  FROM facture f
  WHERE f.mois_facture = p_mois
    AND f.date_emission + INTERVAL (f.id_facture % 25) DAY <= p_aujourdhui
    AND NOT (f.id_contrat % 100 = 7  AND p_mois >= '2026-07-01')
    AND NOT (f.id_contrat % 100 = 57 AND p_mois BETWEEN '2026-07-01' AND '2026-09-01')
    AND NOT EXISTS (SELECT 1 FROM paiement pa WHERE pa.id_facture = f.id_facture);

  -- les retardataires soldent leurs factures de juillet à septembre le 05/11/2026
  IF p_mois = '2026-11-01' THEN
    INSERT INTO paiement (date_paiement, montant, mode_paiement, reference, id_facture)
    SELECT '2026-11-05', f.montant_ttc, 'ESPECES', CONCAT('PAY-', f.id_facture, '-R'), f.id_facture
    FROM facture f
    WHERE f.id_contrat % 100 = 57
      AND f.mois_facture BETWEEN '2026-07-01' AND '2026-09-01'
      AND NOT EXISTS (SELECT 1 FROM paiement pa WHERE pa.id_facture = f.id_facture);
  END IF;

  -- statut des factures d'après le total encaissé
  UPDATE facture f
  JOIN (SELECT id_facture, SUM(montant) AS total FROM paiement GROUP BY id_facture) p
    ON p.id_facture = f.id_facture
  SET f.statut = CASE WHEN p.total >= f.montant_ttc THEN 'PAYEE'
                      WHEN f.statut = 'EMISE'      THEN 'PARTIELLE'
                      ELSE f.statut END
  WHERE f.statut IN ('EMISE', 'PARTIELLE', 'IMPAYEE');
END$$

-- Déroulé de l'année, mois par mois
CREATE PROCEDURE sp_simulation(IN p_debut DATE, IN p_fin DATE, IN p_aujourdhui DATE)
BEGIN
  DECLARE v_mois DATE DEFAULT p_debut;
  DECLARE v_controle DATE;

  WHILE v_mois <= p_fin DO
    -- le 10 du mois : contrôle des relevés puis facturation par lots de 5 000 contrats
    CALL sp_detecter_anomalies(v_mois);

    -- en avril : les fuites de mars sont vérifiées sur le terrain (anomalies traitées),
    -- puis les contrats rejetés en mars sont facturés en rattrapage
    IF v_mois = '2026-04-01' THEN
      UPDATE anomalie
      SET statut = 'TRAITEE', commentaire = CONCAT(commentaire, ' - fuite confirmée sur le terrain')
      WHERE mois = '2026-03-01' AND type_anomalie = 'CONSO_EXCESSIVE' AND statut = 'OUVERTE';
      CALL sp_facturer_mois('2026-03-01', 5000);
      CALL sp_simuler_paiements('2026-03-01', p_aujourdhui);
    END IF;

    CALL sp_facturer_mois(v_mois, 5000);
    CALL sp_simuler_paiements(v_mois, p_aujourdhui);

    -- le 15 du mois : rétablissements puis traitement des impayés
    SET v_controle = LEAST(v_mois + INTERVAL 14 DAY, p_aujourdhui);
    CALL sp_retablir_contrats(v_controle);
    CALL sp_traiter_impayes(v_controle);

    SET v_mois = v_mois + INTERVAL 1 MONTH;
  END WHILE;
END$$

DELIMITER ;

-- ---------- Remise à zéro des données générées (le script peut être relancé) ----------
SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE paiement;
TRUNCATE TABLE coupure;
TRUNCATE TABLE ligne_facture;
TRUNCATE TABLE journal_rejet;
TRUNCATE TABLE facture;
TRUNCATE TABLE lot_facturation;
TRUNCATE TABLE anomalie;
SET FOREIGN_KEY_CHECKS = 1;
UPDATE contrat SET statut = 'ACTIF' WHERE statut <> 'ACTIF';

-- ---------- 2025 : historique, détection des anomalies seulement ----------
CALL sp_detecter_anomalies('2025-02-01');
CALL sp_detecter_anomalies('2025-03-01');
CALL sp_detecter_anomalies('2025-04-01');
CALL sp_detecter_anomalies('2025-05-01');
CALL sp_detecter_anomalies('2025-06-01');
CALL sp_detecter_anomalies('2025-07-01');
CALL sp_detecter_anomalies('2025-08-01');
CALL sp_detecter_anomalies('2025-09-01');
CALL sp_detecter_anomalies('2025-10-01');
CALL sp_detecter_anomalies('2025-11-01');
CALL sp_detecter_anomalies('2025-12-01');

-- ---------- 2026 : cycle complet ----------
CALL sp_simulation('2026-01-01', '2026-12-01', '2026-12-09');

-- ---------- Bilan ----------
SELECT 'anomalie' AS table_name, COUNT(*) AS nb_lignes FROM anomalie
UNION ALL SELECT 'lot_facturation', COUNT(*) FROM lot_facturation
UNION ALL SELECT 'facture',         COUNT(*) FROM facture
UNION ALL SELECT 'ligne_facture',   COUNT(*) FROM ligne_facture
UNION ALL SELECT 'journal_rejet',   COUNT(*) FROM journal_rejet
UNION ALL SELECT 'paiement',        COUNT(*) FROM paiement
UNION ALL SELECT 'coupure',         COUNT(*) FROM coupure;

SELECT statut, COUNT(*) AS nb FROM facture GROUP BY statut;
SELECT motif, COUNT(*) AS nb FROM journal_rejet GROUP BY motif;
