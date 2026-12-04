-- ==========================================================
-- 3Monks — PREVIEW: October Hinjewadi orders that belong to Kharadi
-- ==========================================================
-- Read-only. Changes nothing. Run it before
-- docs/move-hinjewadi-orders-to-kharadi.sql and check the numbers.
--
-- Before admins had to pick a branch, an admin's order went to the
-- first active branch, so Kharadi's orders were saved under Hinjewadi.
-- Hinjewadi's October 2026 orders are really Kharadi's: business days
-- 1–31 Oct, i.e. 1 Oct 03:00 to 1 Nov 03:00 (a business day starts at 3 AM).
--
-- Run:
--   sudo docker compose -f docker-compose.prod.yml exec -T postgres \
--     psql -U postgres -d threemonks -f - < docs/move-hinjewadi-orders-preview.sql
-- ==========================================================

\set ON_ERROR_STOP on

-- 1. Branches. Exactly one name must contain "Hinjewadi" and one "Kharadi".
SELECT id, name, active,
       CASE WHEN name ILIKE '%hinjewadi%' THEN 'FROM (Hinjewadi)'
            WHEN name ILIKE '%kharadi%'   THEN 'TO (Kharadi)' END AS role_in_move
FROM shops
ORDER BY id;

-- 2. What would move: October Hinjewadi orders, grouped by who created them
SELECT u.username, u.role, COUNT(*) AS orders,
       MIN(o.order_date) AS first_order, MAX(o.order_date) AS last_order,
       SUM(o.total_amount) AS total_amount
FROM orders o
JOIN shops s ON s.id = o.shop_id
JOIN users u ON u.id = o.created_by
WHERE s.name ILIKE '%hinjewadi%'
  AND o.order_date >= '2026-10-01 03:00' AND o.order_date < '2026-11-01 03:00'
GROUP BY u.username, u.role
ORDER BY orders DESC;

-- 3. Hinjewadi vs Kharadi by month, all dates (business day starts 3 AM).
--    Only the 2026-10 row moves; other months stay as they are.
SELECT TO_CHAR(o.order_date - INTERVAL '3 hours', 'YYYY-MM') AS month,
       COUNT(*) FILTER (WHERE s.name ILIKE '%hinjewadi%') AS hinjewadi_orders,
       SUM(o.total_amount) FILTER (WHERE s.name ILIKE '%hinjewadi%') AS hinjewadi_amount,
       COUNT(*) FILTER (WHERE s.name ILIKE '%kharadi%') AS kharadi_orders,
       SUM(o.total_amount) FILTER (WHERE s.name ILIKE '%kharadi%') AS kharadi_amount
FROM orders o
JOIN shops s ON s.id = o.shop_id
GROUP BY 1
ORDER BY 1;

-- 4. October business days that have orders under BOTH branches. After the move
--    these days can show the same token number twice (tokens are kept).
SELECT CAST(o.order_date - INTERVAL '3 hours' AS date) AS business_day,
       COUNT(*) FILTER (WHERE s.name ILIKE '%hinjewadi%') AS hinjewadi_orders,
       COUNT(*) FILTER (WHERE s.name ILIKE '%kharadi%') AS kharadi_orders
FROM orders o
JOIN shops s ON s.id = o.shop_id
WHERE o.order_date >= '2026-10-01 03:00' AND o.order_date < '2026-11-01 03:00'
GROUP BY 1
HAVING COUNT(*) FILTER (WHERE s.name ILIKE '%hinjewadi%') > 0
   AND COUNT(*) FILTER (WHERE s.name ILIKE '%kharadi%') > 0
ORDER BY 1;

-- 5. Total that would move
SELECT COUNT(*) AS orders_to_move, SUM(o.total_amount) AS amount_to_move
FROM orders o
JOIN shops s ON s.id = o.shop_id
WHERE s.name ILIKE '%hinjewadi%'
  AND o.order_date >= '2026-10-01 03:00' AND o.order_date < '2026-11-01 03:00';
