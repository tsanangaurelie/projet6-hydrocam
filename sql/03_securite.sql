-- =====================================================
-- HydroCam - Script 03 : sécurité (comptes, rôles, GRANT)
-- À exécuter avec le compte root.
-- Principe du moindre privilège : chaque profil n'a que les droits utiles à son métier.
-- Remplacer les <MOT_DE_PASSE_...> avant d'exécuter (version remplie : 03_securite.local.sql,
-- non versionnée dans Git).
-- =====================================================

-- ---------- 1. Nettoyage (le script peut être relancé) ----------
DROP USER IF EXISTS 'hydrocam_admin'@'localhost';
DROP USER IF EXISTS 'agent_facture'@'localhost';
DROP USER IF EXISTS 'consultant'@'localhost';
DROP ROLE IF EXISTS 'role_facturation', 'role_consultation';

-- ---------- 2. Rôles ----------
CREATE ROLE 'role_facturation', 'role_consultation';

-- Profil 1 : agent de facturation
--   lit toute la base, crée/modifie factures, lots, paiements, anomalies, coupures,
--   exécute les procédures ; ne peut RIEN supprimer ni modifier la structure.
GRANT SELECT  ON hydrocam.*                 TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.lot_facturation TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.facture         TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.ligne_facture   TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.journal_rejet   TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.anomalie        TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.paiement        TO 'role_facturation';
GRANT INSERT, UPDATE ON hydrocam.coupure         TO 'role_facturation';
GRANT EXECUTE ON hydrocam.*                 TO 'role_facturation';

-- Profil 2 : consultant (service client) : lecture seule sur les données clients
GRANT SELECT ON hydrocam.abonne          TO 'role_consultation';
GRANT SELECT ON hydrocam.contrat         TO 'role_consultation';
GRANT SELECT ON hydrocam.compteur        TO 'role_consultation';
GRANT SELECT ON hydrocam.categorie_tarif TO 'role_consultation';
GRANT SELECT ON hydrocam.tranche_tarif   TO 'role_consultation';
GRANT SELECT ON hydrocam.facture         TO 'role_consultation';
GRANT SELECT ON hydrocam.paiement        TO 'role_consultation';

-- ---------- 3. Comptes ----------
CREATE USER 'agent_facture'@'localhost' IDENTIFIED BY '<MOT_DE_PASSE_AGENT>';
GRANT 'role_facturation' TO 'agent_facture'@'localhost';
SET DEFAULT ROLE 'role_facturation' TO 'agent_facture'@'localhost';

CREATE USER 'consultant'@'localhost' IDENTIFIED BY '<MOT_DE_PASSE_CONSULTANT>';
GRANT 'role_consultation' TO 'consultant'@'localhost';
SET DEFAULT ROLE 'role_consultation' TO 'consultant'@'localhost';

-- Compte d'administration de la base (scripts, sauvegardes) : tous les droits,
-- mais seulement sur hydrocam et sur la base de test de restauration.
CREATE USER 'hydrocam_admin'@'localhost' IDENTIFIED BY '<MOT_DE_PASSE_ADMIN>';
GRANT ALL PRIVILEGES ON hydrocam.*         TO 'hydrocam_admin'@'localhost';
GRANT ALL PRIVILEGES ON hydrocam_restore.* TO 'hydrocam_admin'@'localhost';

-- ---------- 4. Vérification ----------
SHOW GRANTS FOR 'role_facturation';
SHOW GRANTS FOR 'role_consultation';
SHOW GRANTS FOR 'agent_facture'@'localhost' USING 'role_facturation';
SHOW GRANTS FOR 'consultant'@'localhost'    USING 'role_consultation';
