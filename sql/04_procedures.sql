-- =====================================================
-- HydroCam - Script 04 : procédures stockées métier
--   sp_detecter_anomalies   : contrôle des relevés d'un mois
--   sp_facturer_mois        : facturation par lots (1 lot = 1 transaction)
--   sp_enregistrer_paiement : encaissement d'un paiement (verrou FOR UPDATE)
--   sp_traiter_impayes      : factures échues -> IMPAYEE, coupure si >= 2 impayées
--   sp_retablir_contrats    : rétablissement des contrats soldés
-- À exécuter avec le compte hydrocam_admin (DEFINER des procédures).
-- =====================================================
USE hydrocam;

DROP PROCEDURE IF EXISTS sp_detecter_anomalies;
DROP PROCEDURE IF EXISTS sp_facturer_mois;
DROP PROCEDURE IF EXISTS sp_enregistrer_paiement;
DROP PROCEDURE IF EXISTS sp_traiter_impayes;
DROP PROCEDURE IF EXISTS sp_retablir_contrats;

DELIMITER $$

-- -----------------------------------------------------
-- 1. Détection des anomalies d'un mois (RG08 à RG10)
--    INDEX_DECROISSANT : index du mois < index du mois précédent
--    CONSO_EXCESSIVE   : consommation du mois > 3 x la moyenne des 3 mois précédents
--    RELEVE_MANQUANT   : contrat actif sans relevé pour le mois
-- -----------------------------------------------------
CREATE PROCEDURE sp_detecter_anomalies(IN p_mois DATE)
BEGIN
  DECLARE v_prec  DATE DEFAULT p_mois - INTERVAL 1 MONTH;
  DECLARE v_prec4 DATE DEFAULT p_mois - INTERVAL 4 MONTH;

  -- relancer la détection d'un mois remplace les anomalies encore ouvertes de ce mois
  DELETE FROM anomalie WHERE mois = p_mois AND statut = 'OUVERTE';

  INSERT INTO anomalie (mois, type_anomalie, statut, commentaire, id_compteur, id_releve)
  SELECT p_mois, 'INDEX_DECROISSANT', 'OUVERTE',
         CONCAT('Index ', r.index_releve, ' < index précédent ', p.index_releve),
         r.id_compteur, r.id_releve
  FROM releve r
  JOIN releve p ON p.id_compteur = r.id_compteur AND p.mois_releve = v_prec
  WHERE r.mois_releve = p_mois
    AND r.index_releve < p.index_releve
    AND NOT EXISTS (SELECT 1 FROM anomalie a
                    WHERE a.id_compteur = r.id_compteur AND a.mois = p_mois
                      AND a.type_anomalie = 'INDEX_DECROISSANT');

  INSERT INTO anomalie (mois, type_anomalie, statut, commentaire, id_compteur, id_releve)
  SELECT p_mois, 'CONSO_EXCESSIVE', 'OUVERTE',
         CONCAT('Conso ', r.index_releve - p.index_releve, ' m3, moyenne des 3 mois précédents ',
                ROUND((p.index_releve - p4.index_releve) / 3, 1), ' m3'),
         r.id_compteur, r.id_releve
  FROM releve r
  JOIN releve p  ON p.id_compteur  = r.id_compteur AND p.mois_releve  = v_prec
  JOIN releve p4 ON p4.id_compteur = r.id_compteur AND p4.mois_releve = v_prec4
  WHERE r.mois_releve = p_mois
    AND p.index_releve > p4.index_releve
    AND r.index_releve - p.index_releve > 3 * ((p.index_releve - p4.index_releve) / 3)
    AND NOT EXISTS (SELECT 1 FROM anomalie a
                    WHERE a.id_compteur = r.id_compteur AND a.mois = p_mois
                      AND a.type_anomalie = 'CONSO_EXCESSIVE');

  INSERT INTO anomalie (mois, type_anomalie, statut, commentaire, id_compteur, id_releve)
  SELECT p_mois, 'RELEVE_MANQUANT', 'OUVERTE', 'Aucun relevé pour ce mois', ct.id_compteur, NULL
  FROM contrat ct
  WHERE ct.statut = 'ACTIF'
    AND NOT EXISTS (SELECT 1 FROM releve r
                    WHERE r.id_compteur = ct.id_compteur AND r.mois_releve = p_mois)
    AND NOT EXISTS (SELECT 1 FROM anomalie a
                    WHERE a.id_compteur = ct.id_compteur AND a.mois = p_mois
                      AND a.type_anomalie = 'RELEVE_MANQUANT');

  SELECT p_mois AS mois, type_anomalie, COUNT(*) AS nb
  FROM anomalie WHERE mois = p_mois GROUP BY type_anomalie;
END$$

-- -----------------------------------------------------
-- 2. Facturation d'un mois par lots de p_taille_lot contrats
--    Chaque lot est une TRANSACTION : soit tout le lot est facturé, soit rien.
--    Les contrats non facturables sont écrits dans JOURNAL_REJET avec leur motif.
--    Relancer la procédure ne facture que les contrats pas encore facturés (rattrapage).
-- -----------------------------------------------------
CREATE PROCEDURE sp_facturer_mois(IN p_mois DATE, IN p_taille_lot INT)
BEGIN
  DECLARE v_prec     DATE DEFAULT p_mois - INTERVAL 1 MONTH;
  DECLARE v_emission DATE DEFAULT p_mois + INTERVAL 9 DAY;
  DECLARE v_debut    INT  DEFAULT 0;
  DECLARE v_max      INT;
  DECLARE v_num      INT;
  DECLARE v_lot      INT;
  DECLARE v_nb_cand  INT;
  DECLARE v_nb_fact  INT;
  DECLARE v_nb_rej   INT;

  -- En cas d'erreur : on annule le lot en cours, on garde une trace ECHEC, on relance l'erreur
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    IF v_num IS NOT NULL THEN
      INSERT INTO lot_facturation (mois_facture, numero_lot, date_fin, statut)
      VALUES (p_mois, v_num, NOW(), 'ECHEC');
    END IF;
    RESIGNAL;
  END;

  -- Grille tarifaire en vigueur pour ce mois (la plus récente dont date_effet <= mois)
  DROP TEMPORARY TABLE IF EXISTS tmp_tarif;
  CREATE TEMPORARY TABLE tmp_tarif AS
  SELECT t.id_tranche, t.id_categorie, t.borne_min, t.borne_max, t.prix_m3
  FROM tranche_tarif t
  WHERE t.date_effet = (SELECT MAX(t2.date_effet) FROM tranche_tarif t2
                        WHERE t2.id_categorie = t.id_categorie AND t2.date_effet <= p_mois);

  SELECT MAX(id_contrat) INTO v_max FROM contrat;
  SELECT IFNULL(MAX(numero_lot), 0) INTO v_num FROM lot_facturation WHERE mois_facture = p_mois;

  WHILE v_debut < v_max DO
    SELECT COUNT(*) INTO v_nb_cand
    FROM contrat ct
    WHERE ct.id_contrat > v_debut AND ct.id_contrat <= v_debut + p_taille_lot
      AND ct.date_debut <= p_mois
      AND NOT EXISTS (SELECT 1 FROM facture f
                      WHERE f.id_contrat = ct.id_contrat AND f.mois_facture = p_mois);

    IF v_nb_cand > 0 THEN
      SET v_num = v_num + 1;

      START TRANSACTION;

      INSERT INTO lot_facturation (mois_facture, numero_lot) VALUES (p_mois, v_num);
      SET v_lot = LAST_INSERT_ID();

      -- a) contrats du lot avec leurs index du mois et du mois précédent
      DROP TEMPORARY TABLE IF EXISTS tmp_cand;
      CREATE TEMPORARY TABLE tmp_cand (
        id_contrat   INT PRIMARY KEY,
        id_compteur  INT,
        statut       VARCHAR(20),
        id_categorie INT,
        redevance    DECIMAL(10,2),
        id_releve    BIGINT NULL,
        idx          INT NULL,
        idx_prec     INT NULL,
        ht           DECIMAL(12,2) NULL,
        motif        VARCHAR(100) NULL
      );
      INSERT INTO tmp_cand (id_contrat, id_compteur, statut, id_categorie, redevance, id_releve, idx, idx_prec)
      SELECT ct.id_contrat, ct.id_compteur, ct.statut, a.id_categorie, cat.redevance_fixe,
             r.id_releve, r.index_releve, p.index_releve
      FROM contrat ct
      JOIN abonne a            ON a.id_abonne = ct.id_abonne
      JOIN categorie_tarif cat ON cat.id_categorie = a.id_categorie
      LEFT JOIN releve r ON r.id_compteur = ct.id_compteur AND r.mois_releve = p_mois
      LEFT JOIN releve p ON p.id_compteur = ct.id_compteur AND p.mois_releve = v_prec
      WHERE ct.id_contrat > v_debut AND ct.id_contrat <= v_debut + p_taille_lot
        AND ct.date_debut <= p_mois
        AND NOT EXISTS (SELECT 1 FROM facture f
                        WHERE f.id_contrat = ct.id_contrat AND f.mois_facture = p_mois);

      -- b) motifs de rejet, par ordre de priorité
      UPDATE tmp_cand SET motif = CONCAT('CONTRAT_', statut) WHERE statut <> 'ACTIF';
      UPDATE tmp_cand SET motif = 'RELEVE_MANQUANT'           WHERE motif IS NULL AND id_releve IS NULL;
      UPDATE tmp_cand SET motif = 'RELEVE_PRECEDENT_MANQUANT' WHERE motif IS NULL AND idx_prec IS NULL;
      UPDATE tmp_cand c
      JOIN anomalie an ON an.id_compteur = c.id_compteur AND an.mois = p_mois AND an.statut = 'OUVERTE'
      SET c.motif = CONCAT('ANOMALIE_OUVERTE : ', an.type_anomalie)
      WHERE c.motif IS NULL;
      UPDATE tmp_cand SET motif = 'INDEX_INCOHERENT' WHERE motif IS NULL AND idx < idx_prec;

      INSERT INTO journal_rejet (motif, id_lot, id_contrat)
      SELECT motif, v_lot, id_contrat FROM tmp_cand WHERE motif IS NOT NULL;
      SET v_nb_rej = ROW_COUNT();

      -- c) découpage de la consommation par tranche (association DETAILLER)
      DROP TEMPORARY TABLE IF EXISTS tmp_lignes;
      CREATE TEMPORARY TABLE tmp_lignes (
        id_contrat INT, id_tranche INT, quantite INT, prix DECIMAL(10,2), montant DECIMAL(12,2),
        PRIMARY KEY (id_contrat, id_tranche)
      );
      INSERT INTO tmp_lignes
      SELECT c.id_contrat, t.id_tranche,
             LEAST(c.idx - c.idx_prec, IFNULL(t.borne_max, c.idx - c.idx_prec)) - t.borne_min,
             t.prix_m3,
             ROUND((LEAST(c.idx - c.idx_prec, IFNULL(t.borne_max, c.idx - c.idx_prec)) - t.borne_min) * t.prix_m3, 2)
      FROM tmp_cand c
      JOIN tmp_tarif t ON t.id_categorie = c.id_categorie
      WHERE c.motif IS NULL
        AND c.idx - c.idx_prec > t.borne_min;

      -- d) montant HT = redevance fixe + somme des lignes
      UPDATE tmp_cand c
      LEFT JOIN (SELECT id_contrat, SUM(montant) AS total FROM tmp_lignes GROUP BY id_contrat) l
             ON l.id_contrat = c.id_contrat
      SET c.ht = c.redevance + IFNULL(l.total, 0)
      WHERE c.motif IS NULL;

      -- e) factures (TVA 19,25 %), puis leurs lignes
      INSERT INTO facture (mois_facture, date_emission, date_echeance, consommation_m3,
                           montant_ht, montant_tva, montant_ttc, statut, id_contrat, id_releve, id_lot)
      SELECT p_mois, v_emission, v_emission + INTERVAL 30 DAY, idx - idx_prec,
             ht, ROUND(ht * 0.1925, 2), ht + ROUND(ht * 0.1925, 2), 'EMISE',
             id_contrat, id_releve, v_lot
      FROM tmp_cand
      WHERE motif IS NULL;
      SET v_nb_fact = ROW_COUNT();

      INSERT INTO ligne_facture (id_facture, id_tranche, quantite_m3, prix_unitaire, montant)
      SELECT f.id_facture, l.id_tranche, l.quantite, l.prix, l.montant
      FROM tmp_lignes l
      JOIN facture f ON f.id_contrat = l.id_contrat AND f.mois_facture = p_mois;

      UPDATE lot_facturation
      SET nb_factures = v_nb_fact, nb_rejets = v_nb_rej, date_fin = NOW(), statut = 'TERMINE'
      WHERE id_lot = v_lot;

      COMMIT;
    END IF;

    SET v_debut = v_debut + p_taille_lot;
  END WHILE;

  DROP TEMPORARY TABLE IF EXISTS tmp_cand;
  DROP TEMPORARY TABLE IF EXISTS tmp_lignes;
  DROP TEMPORARY TABLE IF EXISTS tmp_tarif;

  SELECT mois_facture, COUNT(*) AS nb_lots, SUM(nb_factures) AS nb_factures, SUM(nb_rejets) AS nb_rejets
  FROM lot_facturation WHERE mois_facture = p_mois GROUP BY mois_facture;
END$$

-- -----------------------------------------------------
-- 3. Encaissement d'un paiement (transaction + verrou de ligne)
--    SELECT ... FOR UPDATE pose un verrou exclusif sur la facture :
--    deux guichets qui encaissent la même facture en même temps sont traités
--    l'un après l'autre, ce qui empêche un double encaissement.
-- -----------------------------------------------------
CREATE PROCEDURE sp_enregistrer_paiement(IN p_id_facture BIGINT, IN p_montant DECIMAL(12,2),
                                         IN p_mode VARCHAR(20), IN p_reference VARCHAR(50),
                                         IN p_date DATE)
BEGIN
  DECLARE v_ttc    DECIMAL(12,2);
  DECLARE v_statut VARCHAR(20);
  DECLARE v_deja   DECIMAL(12,2);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT montant_ttc, statut INTO v_ttc, v_statut
  FROM facture WHERE id_facture = p_id_facture
  FOR UPDATE;

  IF v_ttc IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Paiement refusé : facture inexistante';
  END IF;
  IF v_statut IN ('PAYEE', 'ANNULEE') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Paiement refusé : facture déjà réglée ou annulée';
  END IF;

  SELECT IFNULL(SUM(montant), 0) INTO v_deja FROM paiement WHERE id_facture = p_id_facture;

  IF p_montant > v_ttc - v_deja THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Paiement refusé : montant supérieur au reste à payer';
  END IF;

  INSERT INTO paiement (date_paiement, montant, mode_paiement, reference, id_facture)
  VALUES (p_date, p_montant, p_mode, p_reference, p_id_facture);

  UPDATE facture
  SET statut = IF(v_deja + p_montant = v_ttc, 'PAYEE', 'PARTIELLE')
  WHERE id_facture = p_id_facture;

  COMMIT;
END$$

-- -----------------------------------------------------
-- 4. Traitement des impayés à une date (transaction)
--    a) facture échue et non soldée -> IMPAYEE
--    b) contrat actif avec au moins 2 factures impayées -> COUPURE + contrat SUSPENDU
-- -----------------------------------------------------
CREATE PROCEDURE sp_traiter_impayes(IN p_date DATE)
BEGIN
  DECLARE v_nb_impayees INT;
  DECLARE v_nb_coupures INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  UPDATE facture SET statut = 'IMPAYEE'
  WHERE date_echeance < p_date AND statut IN ('EMISE', 'PARTIELLE');
  SET v_nb_impayees = ROW_COUNT();

  DROP TEMPORARY TABLE IF EXISTS tmp_a_couper;
  CREATE TEMPORARY TABLE tmp_a_couper AS
  SELECT f.id_contrat, COUNT(*) AS nb
  FROM facture f
  JOIN contrat c ON c.id_contrat = f.id_contrat
  WHERE f.statut = 'IMPAYEE' AND c.statut = 'ACTIF'
  GROUP BY f.id_contrat
  HAVING COUNT(*) >= 2;

  INSERT INTO coupure (date_coupure, motif, id_contrat)
  SELECT p_date, CONCAT(nb, ' factures impayées'), id_contrat FROM tmp_a_couper;
  SET v_nb_coupures = ROW_COUNT();

  UPDATE contrat c JOIN tmp_a_couper t ON t.id_contrat = c.id_contrat
  SET c.statut = 'SUSPENDU';

  COMMIT;
  DROP TEMPORARY TABLE IF EXISTS tmp_a_couper;

  SELECT p_date AS date_traitement, v_nb_impayees AS factures_passees_impayees,
         v_nb_coupures AS coupures_creees;
END$$

-- -----------------------------------------------------
-- 5. Rétablissement : contrats coupés qui n'ont plus aucune facture impayée
-- -----------------------------------------------------
CREATE PROCEDURE sp_retablir_contrats(IN p_date DATE)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  DROP TEMPORARY TABLE IF EXISTS tmp_a_retablir;
  CREATE TEMPORARY TABLE tmp_a_retablir AS
  SELECT co.id_coupure, co.id_contrat
  FROM coupure co
  WHERE co.date_retablissement IS NULL
    AND NOT EXISTS (SELECT 1 FROM facture f
                    WHERE f.id_contrat = co.id_contrat AND f.statut = 'IMPAYEE');

  UPDATE coupure co JOIN tmp_a_retablir t ON t.id_coupure = co.id_coupure
  SET co.date_retablissement = p_date;

  UPDATE contrat c JOIN tmp_a_retablir t ON t.id_contrat = c.id_contrat
  SET c.statut = 'ACTIF';

  COMMIT;
  DROP TEMPORARY TABLE IF EXISTS tmp_a_retablir;
END$$

DELIMITER ;

SHOW PROCEDURE STATUS WHERE Db = 'hydrocam';
