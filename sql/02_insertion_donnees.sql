-- =====================================================
-- HydroCam - Script 02 : jeu de données de test (MySQL 8)
-- Référentiel + 42 000 abonnés / compteurs / contrats
-- + 24 mois de relevés (janv. 2025 -> déc. 2026) = environ 1 million de lignes
-- Le script peut être relancé : il vide d'abord toutes les tables.
-- =====================================================
USE hydrocam;
SET SESSION cte_max_recursion_depth = 100000;  -- autorise une récursion jusqu'à 100 000
SET SQL_SAFE_UPDATES = 0;                      -- autorise les UPDATE/DELETE de la partie 4

-- ---------- 0. Vider les tables (pour pouvoir relancer le script) ----------
SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE paiement;
TRUNCATE TABLE coupure;
TRUNCATE TABLE ligne_facture;
TRUNCATE TABLE journal_rejet;
TRUNCATE TABLE facture;
TRUNCATE TABLE lot_facturation;
TRUNCATE TABLE anomalie;
TRUNCATE TABLE releve;
TRUNCATE TABLE contrat;
TRUNCATE TABLE compteur;
TRUNCATE TABLE abonne;
TRUNCATE TABLE tranche_tarif;
TRUNCATE TABLE categorie_tarif;
TRUNCATE TABLE tournee;
TRUNCATE TABLE releveur;
TRUNCATE TABLE agence;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------- 1. Table temporaire de nombres 1..42000 ----------
-- Sert de "générateur de lignes" pour les INSERT ... SELECT ci-dessous.
DROP TEMPORARY TABLE IF EXISTS seq;
CREATE TEMPORARY TABLE seq (n INT PRIMARY KEY);
INSERT INTO seq (n)
WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM s WHERE n < 42000)
SELECT n FROM s;

-- ---------- 2. Organisation ----------
INSERT INTO agence (nom_agence, ville, quartier) VALUES
('Agence Douala Akwa',         'Douala',    'Akwa'),
('Agence Douala Bonanjo',      'Douala',    'Bonanjo'),
('Agence Douala Bonamoussadi', 'Douala',    'Bonamoussadi'),
('Agence Douala Ndokoti',      'Douala',    'Ndokoti'),
('Agence Yaoundé Bastos',      'Yaoundé',   'Bastos'),
('Agence Yaoundé Mvog-Mbi',    'Yaoundé',   'Mvog-Mbi'),
('Agence Yaoundé Biyem-Assi',  'Yaoundé',   'Biyem-Assi'),
('Agence Bafoussam Centre',    'Bafoussam', 'Centre'),
('Agence Garoua Centre',       'Garoua',    'Centre'),
('Agence Limbé Down Beach',    'Limbé',     'Down Beach');

-- 120 releveurs répartis sur les 10 agences (12 par agence)
INSERT INTO releveur (matricule, nom, prenom, telephone, id_agence)
SELECT CONCAT('REL', LPAD(n, 4, '0')),
       ELT(1 + n % 10, 'Mbarga','Ngono','Fotso','Tchoupo','Ewane','Nkoulou','Abena','Djoumessi','Kamga','Bello'),
       ELT(1 + n % 8,  'Jean','Marie','Paul','Aïcha','Samuel','Brigitte','Ibrahim','Carine'),
       CONCAT('6', 70000000 + n),
       1 + (n - 1) % 10
FROM seq WHERE n <= 120;

-- 200 tournées ; chaque tournée est confiée à un releveur de la même agence
INSERT INTO tournee (code_tournee, libelle, id_agence, id_releveur)
SELECT CONCAT('T', LPAD(n, 3, '0')),
       CONCAT('Tournée ', n),
       1 + (n - 1) % 10,
       1 + (n - 1) % 120
FROM seq WHERE n <= 200;

-- ---------- 3. Tarification (montants en FCFA) ----------
INSERT INTO categorie_tarif (libelle, redevance_fixe) VALUES
('DOMESTIQUE', 1500), ('SOCIAL', 750), ('PROFESSIONNEL', 3000), ('ADMINISTRATION', 2500);

-- Grille 2025 : 3 tranches par catégorie (0-10 m³, 10-30 m³, plus de 30 m³)
INSERT INTO tranche_tarif (numero_tranche, borne_min, borne_max, prix_m3, date_effet, id_categorie) VALUES
(1, 0, 10, 250, '2025-01-01', 1), (2, 10, 30, 400, '2025-01-01', 1), (3, 30, NULL, 600, '2025-01-01', 1),
(1, 0, 10, 150, '2025-01-01', 2), (2, 10, 30, 250, '2025-01-01', 2), (3, 30, NULL, 600, '2025-01-01', 2),
(1, 0, 10, 500, '2025-01-01', 3), (2, 10, 30, 550, '2025-01-01', 3), (3, 30, NULL, 650, '2025-01-01', 3),
(1, 0, 10, 450, '2025-01-01', 4), (2, 10, 30, 450, '2025-01-01', 4), (3, 30, NULL, 500, '2025-01-01', 4);

-- Grille 2026 : mêmes tranches, prix augmentés de 5 %
INSERT INTO tranche_tarif (numero_tranche, borne_min, borne_max, prix_m3, date_effet, id_categorie)
SELECT numero_tranche, borne_min, borne_max, ROUND(prix_m3 * 1.05, 2), '2026-01-01', id_categorie
FROM tranche_tarif WHERE date_effet = '2025-01-01';

-- ---------- 4. Abonnés, compteurs, contrats (42 000 chacun) ----------
-- Répartition : 70 % domestique, 10 % social, 15 % professionnel, 5 % administration
INSERT INTO abonne (numero_abonne, nom, prenom, telephone, adresse, id_categorie)
SELECT CONCAT('AB', LPAD(n, 6, '0')),
       ELT(1 + n % 12, 'Mbarga','Ngono','Fotso','Tchoupo','Ewane','Nkoulou','Abena','Djoumessi','Kamga','Bello','Etoundi','Moukoko'),
       ELT(1 + n % 10, 'Jean','Marie','Paul','Aïcha','Samuel','Brigitte','Ibrahim','Carine','Rodrigue','Estelle'),
       CONCAT('69', LPAD(n, 7, '0')),
       CONCAT('Rue ', 100 + n % 900, ', lot ', n),
       CASE WHEN n % 20 < 14 THEN 1 WHEN n % 20 < 16 THEN 2 WHEN n % 20 < 19 THEN 3 ELSE 4 END
FROM seq;

INSERT INTO compteur (numero_serie, calibre, date_pose, statut, id_tournee)
SELECT CONCAT('CPT-', LPAD(n, 7, '0')),
       CASE WHEN n % 20 >= 16 THEN 'DN25' WHEN n % 2 = 0 THEN 'DN20' ELSE 'DN15' END,
       DATE_ADD('2020-01-01', INTERVAL n % 1500 DAY),
       'ACTIF',
       1 + (n - 1) % 200
FROM seq;

-- Un contrat par abonné : l'abonné n a le compteur n
INSERT INTO contrat (numero_contrat, date_debut, statut, id_abonne, id_compteur)
SELECT CONCAT('CTR', LPAD(n, 6, '0')),
       DATE_ADD('2020-01-01', INTERVAL n % 1500 DAY),
       'ACTIF', n, n
FROM seq;

-- ---------- 5. Relevés : 24 mois x 42 000 compteurs ----------
-- Index = index de départ + consommation moyenne x nombre de mois + petite variation (0 à 5).
-- La consommation moyenne d'un compteur est entre 8 et 22 m³/mois : l'index croît donc toujours.
-- Un INSERT par mois (42 000 lignes) pour rester sous le délai d'attente de Workbench.
-- Le releveur est celui de la tournée du compteur.
INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-01-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 1 + (c.id_compteur * 7 + 0 * 13) % 6,
       DATE_ADD('2025-01-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-02-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 2 + (c.id_compteur * 7 + 1 * 13) % 6,
       DATE_ADD('2025-02-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-03-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 3 + (c.id_compteur * 7 + 2 * 13) % 6,
       DATE_ADD('2025-03-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-04-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 4 + (c.id_compteur * 7 + 3 * 13) % 6,
       DATE_ADD('2025-04-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-05-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 5 + (c.id_compteur * 7 + 4 * 13) % 6,
       DATE_ADD('2025-05-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-06-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 6 + (c.id_compteur * 7 + 5 * 13) % 6,
       DATE_ADD('2025-06-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-07-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 7 + (c.id_compteur * 7 + 6 * 13) % 6,
       DATE_ADD('2025-07-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-08-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 8 + (c.id_compteur * 7 + 7 * 13) % 6,
       DATE_ADD('2025-08-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-09-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 9 + (c.id_compteur * 7 + 8 * 13) % 6,
       DATE_ADD('2025-09-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-10-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 10 + (c.id_compteur * 7 + 9 * 13) % 6,
       DATE_ADD('2025-10-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-11-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 11 + (c.id_compteur * 7 + 10 * 13) % 6,
       DATE_ADD('2025-11-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2025-12-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 12 + (c.id_compteur * 7 + 11 * 13) % 6,
       DATE_ADD('2025-12-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-01-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 13 + (c.id_compteur * 7 + 12 * 13) % 6,
       DATE_ADD('2026-01-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-02-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 14 + (c.id_compteur * 7 + 13 * 13) % 6,
       DATE_ADD('2026-02-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-03-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 15 + (c.id_compteur * 7 + 14 * 13) % 6,
       DATE_ADD('2026-03-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-04-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 16 + (c.id_compteur * 7 + 15 * 13) % 6,
       DATE_ADD('2026-04-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-05-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 17 + (c.id_compteur * 7 + 16 * 13) % 6,
       DATE_ADD('2026-05-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-06-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 18 + (c.id_compteur * 7 + 17 * 13) % 6,
       DATE_ADD('2026-06-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-07-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 19 + (c.id_compteur * 7 + 18 * 13) % 6,
       DATE_ADD('2026-07-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-08-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 20 + (c.id_compteur * 7 + 19 * 13) % 6,
       DATE_ADD('2026-08-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-09-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 21 + (c.id_compteur * 7 + 20 * 13) % 6,
       DATE_ADD('2026-09-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-10-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 22 + (c.id_compteur * 7 + 21 * 13) % 6,
       DATE_ADD('2026-10-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-11-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 23 + (c.id_compteur * 7 + 22 * 13) % 6,
       DATE_ADD('2026-11-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;

INSERT INTO releve (mois_releve, index_releve, date_releve, id_compteur, id_releveur)
SELECT '2026-12-01', (c.id_compteur % 1000) * 10 + (8 + c.id_compteur % 15) * 24 + (c.id_compteur * 7 + 23 * 13) % 6,
       DATE_ADD('2026-12-01', INTERVAL c.id_compteur % 8 DAY), c.id_compteur, t.id_releveur
FROM compteur c JOIN tournee t ON t.id_tournee = c.id_tournee;


-- ---------- 6. Anomalies volontaires (pour tester la détection plus tard) ----------
-- 6a. Index décroissant : 42 compteurs (id se terminant par 001), relevé de novembre 2025
UPDATE releve SET index_releve = index_releve - 50
WHERE mois_releve = '2025-11-01' AND id_compteur % 1000 = 1;

-- 6b. Consommation excessive (fuite de 500 m³) : compteurs ...002, à partir de mars 2026
UPDATE releve SET index_releve = index_releve + 500
WHERE mois_releve >= '2026-03-01' AND id_compteur % 1000 = 2;

-- 6c. Relevé manquant : compteurs ...003, juin 2026
DELETE FROM releve
WHERE mois_releve = '2026-06-01' AND id_compteur % 1000 = 3;

-- ---------- 7. Nettoyage ----------
DROP TEMPORARY TABLE IF EXISTS seq;
SET SQL_SAFE_UPDATES = 1;

-- ---------- 8. Vérifications ----------
SELECT 'agence' AS table_name, COUNT(*) AS nb_lignes FROM agence
UNION ALL SELECT 'releveur',        COUNT(*) FROM releveur
UNION ALL SELECT 'tournee',         COUNT(*) FROM tournee
UNION ALL SELECT 'categorie_tarif', COUNT(*) FROM categorie_tarif
UNION ALL SELECT 'tranche_tarif',   COUNT(*) FROM tranche_tarif
UNION ALL SELECT 'abonne',          COUNT(*) FROM abonne
UNION ALL SELECT 'compteur',        COUNT(*) FROM compteur
UNION ALL SELECT 'contrat',         COUNT(*) FROM contrat
UNION ALL SELECT 'releve',          COUNT(*) FROM releve;

-- Nombre de relevés par mois (42 000, sauf juin 2026 : 41 958)
SELECT mois_releve, COUNT(*) AS nb_releves
FROM releve GROUP BY mois_releve ORDER BY mois_releve;
