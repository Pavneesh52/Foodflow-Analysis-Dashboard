-- ============================================================
-- FoodFlow | 04_joins.sql
-- Topics: INNER / LEFT JOIN, aggregation across tables
-- Relationships: users 1-to-many sessions; sessions 1-to-many events;
--                users 1-to-many orders; orders link to sessions by session_id.
-- ============================================================

-- J1. Orders per user (LEFT JOIN keeps users who never ordered)
SELECT u.user_id, COUNT(o.order_id) AS delivered_orders
FROM clean_users u
LEFT JOIN clean_orders o
       ON o.user_id = u.user_id AND o.order_status = 'delivered'
GROUP BY u.user_id
ORDER BY delivered_orders DESC
LIMIT 20;

-- J2. Registered users who never opened a clean session
SELECT COUNT(*) AS users_with_no_session
FROM clean_users u
LEFT JOIN clean_sessions s ON s.user_id = u.user_id
WHERE s.session_id IS NULL;

-- J3. Users and purchasers by acquisition channel (which channel brings buyers?)
WITH buyers AS (
    SELECT DISTINCT user_id FROM clean_orders WHERE order_status = 'delivered'
)
SELECT u.acquisition_channel,
       COUNT(*)                                  AS users,
       COUNT(b.user_id)                          AS purchasers,
       ROUND(100.0 * COUNT(b.user_id) / COUNT(*), 1) AS purchaser_pct
FROM clean_users u
LEFT JOIN buyers b ON b.user_id = u.user_id
GROUP BY u.acquisition_channel
ORDER BY purchaser_pct DESC;

-- J4. Purchasers by city
WITH buyers AS (
    SELECT DISTINCT user_id FROM clean_orders WHERE order_status = 'delivered'
)
SELECT u.city,
       COUNT(*)         AS users,
       COUNT(b.user_id) AS purchasers,
       ROUND(100.0 * COUNT(b.user_id) / COUNT(*), 1) AS purchaser_pct
FROM clean_users u
LEFT JOIN buyers b ON b.user_id = u.user_id
GROUP BY u.city
ORDER BY purchaser_pct DESC;

-- J5. Which device do orders come from? (order -> session -> device)
SELECT s.device,
       COUNT(*)                   AS orders,
       ROUND(AVG(o.order_value),2) AS avg_order_value
FROM clean_orders o
JOIN clean_sessions s ON s.session_id = o.session_id
WHERE o.order_status = 'delivered'
GROUP BY s.device
ORDER BY orders DESC;

-- J6. Order value by acquisition channel
SELECT u.acquisition_channel,
       COUNT(*)                     AS orders,
       ROUND(SUM(o.order_value), 0) AS order_value
FROM clean_orders o
JOIN clean_users u ON u.user_id = o.user_id
WHERE o.order_status = 'delivered'
GROUP BY u.acquisition_channel
ORDER BY order_value DESC;

-- J7. Join check: orders whose session is not in the clean session list
SELECT COUNT(*) AS orders_without_clean_session
FROM clean_orders o
LEFT JOIN clean_sessions s ON s.session_id = o.session_id
WHERE s.session_id IS NULL;
