-- ==========================================================
-- 3Monks — move every Hinjewadi order to Kharadi
-- ==========================================================
-- Before admins had to pick a branch, an admin's order went to the
-- first active branch, so Kharadi's orders were saved under Hinjewadi.
-- This moves ALL orders currently under Hinjewadi to Kharadi.
--
-- Only orders.shop_id changes. Items, amounts, parcel charges, payment
-- mode, dates and token numbers stay as they are (a day can show the
-- same token twice). Stock is not touched.
--
-- Run docs/move-hinjewadi-orders-preview.sql first and check the numbers.
--
-- TAKE A BACKUP FIRST:
--   sudo docker compose -f docker-compose.prod.yml exec -T postgres \
--     pg_dump -U postgres threemonks | gzip > ~/threemonks-$(date +%F).sql.gz
--
-- Then run:
--   sudo docker compose -f docker-compose.prod.yml exec -T postgres \
--     psql -U postgres -d threemonks -f - < docs/move-hinjewadi-orders-to-kharadi.sql
--
-- Safe to run again: it only picks up orders still under Hinjewadi.
--
-- UNDO (puts the moved orders back under Hinjewadi):
--   BEGIN;
--   UPDATE orders o SET shop_id = m.from_shop_id
--   FROM order_shop_moves m WHERE m.order_id = o.id;
--   DELETE FROM order_shop_moves;
--   COMMIT;
-- ==========================================================

\set ON_ERROR_STOP on

BEGIN;

-- Exactly one branch each, or stop before changing anything
DO $$
DECLARE
    from_count int;
    to_count int;
BEGIN
    SELECT COUNT(*) INTO from_count FROM shops WHERE name ILIKE '%hinjewadi%';
    SELECT COUNT(*) INTO to_count FROM shops WHERE name ILIKE '%kharadi%';
    IF from_count <> 1 OR to_count <> 1 THEN
        RAISE EXCEPTION 'Expected one Hinjewadi and one Kharadi branch, found % and %', from_count, to_count;
    END IF;
END $$;

-- Record of what moved, for the undo above
CREATE TABLE IF NOT EXISTS order_shop_moves (
    order_id     BIGINT PRIMARY KEY,
    from_shop_id BIGINT NOT NULL,
    to_shop_id   BIGINT NOT NULL,
    moved_at     TIMESTAMP NOT NULL DEFAULT NOW()
);

INSERT INTO order_shop_moves (order_id, from_shop_id, to_shop_id)
SELECT o.id, o.shop_id, (SELECT id FROM shops WHERE name ILIKE '%kharadi%')
FROM orders o
WHERE o.shop_id = (SELECT id FROM shops WHERE name ILIKE '%hinjewadi%')
ON CONFLICT (order_id) DO UPDATE
    SET from_shop_id = EXCLUDED.from_shop_id,
        to_shop_id = EXCLUDED.to_shop_id,
        moved_at = NOW();

UPDATE orders
SET shop_id = (SELECT id FROM shops WHERE name ILIKE '%kharadi%')
WHERE shop_id = (SELECT id FROM shops WHERE name ILIKE '%hinjewadi%');

-- Check: Hinjewadi must have no orders left
DO $$
DECLARE
    left_over int;
BEGIN
    SELECT COUNT(*) INTO left_over FROM orders
    WHERE shop_id = (SELECT id FROM shops WHERE name ILIKE '%hinjewadi%');
    IF left_over <> 0 THEN
        RAISE EXCEPTION '% orders are still under Hinjewadi; nothing was changed', left_over;
    END IF;
END $$;

-- What moved in this run
SELECT COUNT(*) AS orders_moved, SUM(o.total_amount) AS amount_moved,
       MIN(o.order_date) AS first_order, MAX(o.order_date) AS last_order
FROM order_shop_moves m
JOIN orders o ON o.id = m.order_id
WHERE m.moved_at = NOW();

COMMIT;
