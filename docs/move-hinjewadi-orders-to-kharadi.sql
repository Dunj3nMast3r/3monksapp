-- ==========================================================
-- 3Monks — move October's Hinjewadi orders to Kharadi
-- ==========================================================
-- Before admins had to pick a branch, an admin's order went to the
-- first active branch, so Kharadi's orders were saved under Hinjewadi.
-- This moves the Hinjewadi orders of October 2026 to Kharadi:
-- business days 1–31 Oct, i.e. 1 Oct 03:00 to 1 Nov 03:00 India time
-- (a business day starts at 3 AM). Orders on other dates stay where they are.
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
-- Safe to run again: it only picks up October orders still under Hinjewadi.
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
  AND o.order_date >= '2026-10-01 03:00' AND o.order_date < '2026-11-01 03:00'
ON CONFLICT (order_id) DO UPDATE
    SET from_shop_id = EXCLUDED.from_shop_id,
        to_shop_id = EXCLUDED.to_shop_id,
        moved_at = NOW();

UPDATE orders o
SET shop_id = (SELECT id FROM shops WHERE name ILIKE '%kharadi%')
WHERE o.shop_id = (SELECT id FROM shops WHERE name ILIKE '%hinjewadi%')
  AND o.order_date >= '2026-10-01 03:00' AND o.order_date < '2026-11-01 03:00';

-- Check: Hinjewadi must have no October orders left
DO $$
DECLARE
    left_over int;
BEGIN
    SELECT COUNT(*) INTO left_over FROM orders o
    WHERE o.shop_id = (SELECT id FROM shops WHERE name ILIKE '%hinjewadi%')
      AND o.order_date >= '2026-10-01 03:00' AND o.order_date < '2026-11-01 03:00';
    IF left_over <> 0 THEN
        RAISE EXCEPTION '% October orders are still under Hinjewadi; nothing was changed', left_over;
    END IF;
END $$;

-- What moved in this run
SELECT COUNT(*) AS orders_moved, SUM(o.total_amount) AS amount_moved,
       MIN(o.order_date) AS first_order, MAX(o.order_date) AS last_order
FROM order_shop_moves m
JOIN orders o ON o.id = m.order_id
WHERE m.moved_at = NOW();

COMMIT;
