-- =====================================================
-- HydroCam - Script de création de la base (MySQL 8)
-- =====================================================
DROP DATABASE IF EXISTS hydrocam;
CREATE DATABASE hydrocam CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE hydrocam;

-- ---------- Organisation ----------
CREATE TABLE agence (
  id_agence   INT AUTO_INCREMENT PRIMARY KEY,
  nom_agence  VARCHAR(100) NOT NULL UNIQUE,
  ville       VARCHAR(50)  NOT NULL,
  quartier    VARCHAR(50)  NOT NULL
);

CREATE TABLE releveur (
  id_releveur INT AUTO_INCREMENT PRIMARY KEY,
  matricule   VARCHAR(20) NOT NULL UNIQUE,
  nom         VARCHAR(50) NOT NULL,
  prenom      VARCHAR(50),
  telephone   VARCHAR(20) NOT NULL,
  id_agence   INT NOT NULL,
  CONSTRAINT fk_releveur_agence FOREIGN KEY (id_agence) REFERENCES agence(id_agence)
);

CREATE TABLE tournee (
  id_tournee   INT AUTO_INCREMENT PRIMARY KEY,
  code_tournee VARCHAR(20)  NOT NULL UNIQUE,
  libelle      VARCHAR(100) NOT NULL,
  id_agence    INT NOT NULL,
  id_releveur  INT NOT NULL,
  CONSTRAINT fk_tournee_agence   FOREIGN KEY (id_agence)   REFERENCES agence(id_agence),
  CONSTRAINT fk_tournee_releveur FOREIGN KEY (id_releveur) REFERENCES releveur(id_releveur)
);

-- ---------- Tarification ----------
CREATE TABLE categorie_tarif (
  id_categorie   INT AUTO_INCREMENT PRIMARY KEY,
  libelle        VARCHAR(50)   NOT NULL UNIQUE,
  redevance_fixe DECIMAL(10,2) NOT NULL,
  CONSTRAINT ck_categorie_redevance CHECK (redevance_fixe >= 0)
);

CREATE TABLE tranche_tarif (
  id_tranche     INT AUTO_INCREMENT PRIMARY KEY,
  numero_tranche INT           NOT NULL,
  borne_min      INT           NOT NULL,
  borne_max      INT,
  prix_m3        DECIMAL(10,2) NOT NULL,
  date_effet     DATE          NOT NULL,
  id_categorie   INT           NOT NULL,
  CONSTRAINT fk_tranche_categorie FOREIGN KEY (id_categorie) REFERENCES categorie_tarif(id_categorie),
  CONSTRAINT uq_tranche UNIQUE (id_categorie, numero_tranche, date_effet),
  CONSTRAINT ck_tranche_bornes CHECK (borne_min >= 0 AND (borne_max IS NULL OR borne_max > borne_min)),
  CONSTRAINT ck_tranche_prix   CHECK (prix_m3 >= 0)
);

-- ---------- Abonnés, compteurs, contrats ----------
CREATE TABLE abonne (
  id_abonne     INT AUTO_INCREMENT PRIMARY KEY,
  numero_abonne VARCHAR(20)  NOT NULL UNIQUE,
  nom           VARCHAR(50)  NOT NULL,
  prenom        VARCHAR(50),
  telephone     VARCHAR(20)  NOT NULL,
  adresse       VARCHAR(150) NOT NULL,
  id_categorie  INT NOT NULL,
  CONSTRAINT fk_abonne_categorie FOREIGN KEY (id_categorie) REFERENCES categorie_tarif(id_categorie)
);

CREATE TABLE compteur (
  id_compteur  INT AUTO_INCREMENT PRIMARY KEY,
  numero_serie VARCHAR(30) NOT NULL UNIQUE,
  calibre      VARCHAR(10) NOT NULL,
  date_pose    DATE        NOT NULL,
  statut       VARCHAR(20) NOT NULL DEFAULT 'ACTIF',
  id_tournee   INT NOT NULL,
  CONSTRAINT fk_compteur_tournee FOREIGN KEY (id_tournee) REFERENCES tournee(id_tournee),
  CONSTRAINT ck_compteur_statut CHECK (statut IN ('ACTIF','DEPOSE','HORS_SERVICE'))
);

CREATE TABLE contrat (
  id_contrat     INT AUTO_INCREMENT PRIMARY KEY,
  numero_contrat VARCHAR(20) NOT NULL UNIQUE,
  date_debut     DATE        NOT NULL,
  date_fin       DATE,
  statut         VARCHAR(20) NOT NULL DEFAULT 'ACTIF',
  id_abonne      INT NOT NULL,
  id_compteur    INT NOT NULL,
  CONSTRAINT fk_contrat_abonne   FOREIGN KEY (id_abonne)   REFERENCES abonne(id_abonne),
  CONSTRAINT fk_contrat_compteur FOREIGN KEY (id_compteur) REFERENCES compteur(id_compteur),
  CONSTRAINT ck_contrat_statut CHECK (statut IN ('ACTIF','SUSPENDU','RESILIE')),
  CONSTRAINT ck_contrat_dates  CHECK (date_fin IS NULL OR date_fin >= date_debut)
);

-- ---------- Relevés (table partitionnée par mois) ----------
-- MySQL interdit les clés étrangères sur une table partitionnée :
-- l'existence du compteur et du releveur est contrôlée par trigger (RG19).
CREATE TABLE releve (
  id_releve    BIGINT AUTO_INCREMENT,
  mois_releve  DATE NOT NULL,
  index_releve INT  NOT NULL,
  date_releve  DATE NOT NULL,
  id_compteur  INT  NOT NULL,
  id_releveur  INT  NOT NULL,
  PRIMARY KEY (id_releve, mois_releve),
  UNIQUE KEY uq_releve_compteur_mois (id_compteur, mois_releve),
  CONSTRAINT ck_releve_index CHECK (index_releve >= 0),
  CONSTRAINT ck_releve_mois  CHECK (DAY(mois_releve) = 1)
)
PARTITION BY RANGE COLUMNS (mois_releve) (
  PARTITION p2025_01 VALUES LESS THAN ('2025-02-01'),
  PARTITION p2025_02 VALUES LESS THAN ('2025-03-01'),
  PARTITION p2025_03 VALUES LESS THAN ('2025-04-01'),
  PARTITION p2025_04 VALUES LESS THAN ('2025-05-01'),
  PARTITION p2025_05 VALUES LESS THAN ('2025-06-01'),
  PARTITION p2025_06 VALUES LESS THAN ('2025-07-01'),
  PARTITION p2025_07 VALUES LESS THAN ('2025-08-01'),
  PARTITION p2025_08 VALUES LESS THAN ('2025-09-01'),
  PARTITION p2025_09 VALUES LESS THAN ('2025-10-01'),
  PARTITION p2025_10 VALUES LESS THAN ('2025-11-01'),
  PARTITION p2025_11 VALUES LESS THAN ('2025-12-01'),
  PARTITION p2025_12 VALUES LESS THAN ('2026-01-01'),
  PARTITION p2026_01 VALUES LESS THAN ('2026-02-01'),
  PARTITION p2026_02 VALUES LESS THAN ('2026-03-01'),
  PARTITION p2026_03 VALUES LESS THAN ('2026-04-01'),
  PARTITION p2026_04 VALUES LESS THAN ('2026-05-01'),
  PARTITION p2026_05 VALUES LESS THAN ('2026-06-01'),
  PARTITION p2026_06 VALUES LESS THAN ('2026-07-01'),
  PARTITION p2026_07 VALUES LESS THAN ('2026-08-01'),
  PARTITION p2026_08 VALUES LESS THAN ('2026-09-01'),
  PARTITION p2026_09 VALUES LESS THAN ('2026-10-01'),
  PARTITION p2026_10 VALUES LESS THAN ('2026-11-01'),
  PARTITION p2026_11 VALUES LESS THAN ('2026-12-01'),
  PARTITION p2026_12 VALUES LESS THAN ('2027-01-01'),
  PARTITION p_futur  VALUES LESS THAN (MAXVALUE)
);

CREATE TABLE anomalie (
  id_anomalie    INT AUTO_INCREMENT PRIMARY KEY,
  mois           DATE        NOT NULL,
  type_anomalie  VARCHAR(30) NOT NULL,
  date_detection DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  statut         VARCHAR(20) NOT NULL DEFAULT 'OUVERTE',
  commentaire    VARCHAR(255),
  id_compteur    INT NOT NULL,
  id_releve      BIGINT,           -- NULL pour un relevé manquant (RG08)
  CONSTRAINT fk_anomalie_compteur FOREIGN KEY (id_compteur) REFERENCES compteur(id_compteur),
  CONSTRAINT ck_anomalie_type   CHECK (type_anomalie IN ('INDEX_DECROISSANT','CONSO_EXCESSIVE','RELEVE_MANQUANT')),
  CONSTRAINT ck_anomalie_statut CHECK (statut IN ('OUVERTE','TRAITEE','REJETEE'))
);

-- ---------- Facturation ----------
CREATE TABLE lot_facturation (
  id_lot       INT AUTO_INCREMENT PRIMARY KEY,
  mois_facture DATE        NOT NULL,
  numero_lot   INT         NOT NULL,
  date_debut   DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  date_fin     DATETIME,
  nb_factures  INT         NOT NULL DEFAULT 0,
  nb_rejets    INT         NOT NULL DEFAULT 0,
  statut       VARCHAR(20) NOT NULL DEFAULT 'EN_COURS',
  CONSTRAINT uq_lot UNIQUE (mois_facture, numero_lot),
  CONSTRAINT ck_lot_statut CHECK (statut IN ('EN_COURS','TERMINE','ECHEC'))
);

CREATE TABLE facture (
  id_facture      BIGINT AUTO_INCREMENT PRIMARY KEY,
  mois_facture    DATE          NOT NULL,
  date_emission   DATE          NOT NULL,
  date_echeance   DATE          NOT NULL,
  consommation_m3 INT           NOT NULL,
  montant_ht      DECIMAL(12,2) NOT NULL,
  montant_tva     DECIMAL(12,2) NOT NULL,
  montant_ttc     DECIMAL(12,2) NOT NULL,
  statut          VARCHAR(20)   NOT NULL DEFAULT 'EMISE',
  id_contrat      INT    NOT NULL,
  id_releve       BIGINT NOT NULL,  -- pas de FK (RELEVE est partitionnée) : contrôle par trigger
  id_lot          INT    NOT NULL,
  CONSTRAINT fk_facture_contrat FOREIGN KEY (id_contrat) REFERENCES contrat(id_contrat),
  CONSTRAINT fk_facture_lot     FOREIGN KEY (id_lot)     REFERENCES lot_facturation(id_lot),
  CONSTRAINT uq_facture_contrat_mois UNIQUE (id_contrat, mois_facture),
  CONSTRAINT uq_facture_releve       UNIQUE (id_releve),
  CONSTRAINT ck_facture_conso   CHECK (consommation_m3 >= 0),
  CONSTRAINT ck_facture_montant CHECK (montant_ht >= 0 AND montant_tva >= 0 AND montant_ttc = montant_ht + montant_tva),
  CONSTRAINT ck_facture_dates   CHECK (date_echeance >= date_emission),
  CONSTRAINT ck_facture_statut  CHECK (statut IN ('EMISE','PARTIELLE','PAYEE','IMPAYEE','ANNULEE'))
);

CREATE TABLE ligne_facture (            -- association DETAILLER
  id_facture    BIGINT        NOT NULL,
  id_tranche    INT           NOT NULL,
  quantite_m3   INT           NOT NULL,
  prix_unitaire DECIMAL(10,2) NOT NULL,
  montant       DECIMAL(12,2) NOT NULL,
  PRIMARY KEY (id_facture, id_tranche),
  CONSTRAINT fk_ligne_facture FOREIGN KEY (id_facture) REFERENCES facture(id_facture) ON DELETE CASCADE,
  CONSTRAINT fk_ligne_tranche FOREIGN KEY (id_tranche) REFERENCES tranche_tarif(id_tranche),
  CONSTRAINT ck_ligne_valeurs CHECK (quantite_m3 > 0 AND prix_unitaire >= 0 AND montant >= 0)
);

CREATE TABLE journal_rejet (
  id_rejet   INT AUTO_INCREMENT PRIMARY KEY,
  motif      VARCHAR(100) NOT NULL,
  date_rejet DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  id_lot     INT NOT NULL,
  id_contrat INT NOT NULL,
  CONSTRAINT fk_rejet_lot     FOREIGN KEY (id_lot)     REFERENCES lot_facturation(id_lot),
  CONSTRAINT fk_rejet_contrat FOREIGN KEY (id_contrat) REFERENCES contrat(id_contrat)
);

-- ---------- Encaissement et coupures ----------
CREATE TABLE paiement (
  id_paiement   BIGINT AUTO_INCREMENT PRIMARY KEY,
  date_paiement DATE          NOT NULL,
  montant       DECIMAL(12,2) NOT NULL,
  mode_paiement VARCHAR(20)   NOT NULL,
  reference     VARCHAR(50)   UNIQUE,
  id_facture    BIGINT NOT NULL,
  CONSTRAINT fk_paiement_facture FOREIGN KEY (id_facture) REFERENCES facture(id_facture),
  CONSTRAINT ck_paiement_montant CHECK (montant > 0),
  CONSTRAINT ck_paiement_mode    CHECK (mode_paiement IN ('ESPECES','MOBILE_MONEY','VIREMENT','CHEQUE'))
);

CREATE TABLE coupure (
  id_coupure          INT AUTO_INCREMENT PRIMARY KEY,
  date_coupure        DATE         NOT NULL,
  date_retablissement DATE,
  motif               VARCHAR(100) NOT NULL,
  id_contrat          INT NOT NULL,
  CONSTRAINT fk_coupure_contrat FOREIGN KEY (id_contrat) REFERENCES contrat(id_contrat),
  CONSTRAINT ck_coupure_dates CHECK (date_retablissement IS NULL OR date_retablissement >= date_coupure)
);

-- ---------- Triggers : intégrité référentielle autour de RELEVE ----------
DELIMITER $$

CREATE TRIGGER trg_releve_bi BEFORE INSERT ON releve
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM compteur WHERE id_compteur = NEW.id_compteur) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'RG19 : compteur inexistant';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM releveur WHERE id_releveur = NEW.id_releveur) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'RG19 : releveur inexistant';
  END IF;
END$$

CREATE TRIGGER trg_facture_bi BEFORE INSERT ON facture
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM releve WHERE id_releve = NEW.id_releve) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Facture : releve inexistant';
  END IF;
END$$

DELIMITER ;

USE hydrocam;
SHOW TABLES;   -- doit afficher 16 tables

SELECT PARTITION_NAME, TABLE_ROWS
FROM information_schema.PARTITIONS
WHERE TABLE_SCHEMA = 'hydrocam' AND TABLE_NAME = 'releve';   -- doit afficher 25 partitions