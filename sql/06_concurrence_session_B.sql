-- =====================================================
-- HydroCam - Test de concurrence : SESSION B (guichet 2)
-- À lancer pendant que la session A attend (voir 06_concurrence_session_A.sql).
-- B veut encaisser la MÊME facture au même moment.
-- Résultat attendu : B attend que A libère le verrou (environ 6 s),
-- puis son paiement est refusé ("facture déjà réglée") -> pas de double encaissement.
-- =====================================================
USE hydrocam;
DO SLEEP(2);
-- lecture cohérente non bloquante (SELECT simple) : A n'a pas encore validé,
-- B voit donc encore la facture EMISE et choisit la même facture que A.
-- (Attention : "SET @f := (SELECT ...)" serait une lecture verrouillante qui attendrait A.)
SELECT id_facture, montant_ttc INTO @f, @ttc
FROM facture
WHERE mois_facture = '2026-12-01' AND statut = 'EMISE'
ORDER BY id_facture DESC
LIMIT 1;
SELECT NOW(6) AS debut_session_B, @f AS facture, @ttc AS montant;

CALL sp_enregistrer_paiement(@f, @ttc, 'MOBILE_MONEY', CONCAT('CONC-B-', @f), '2026-12-09');

SELECT NOW(6) AS fin_session_B;
SELECT reference, montant FROM paiement WHERE id_facture = @f;   -- un seul paiement : CONC-A
