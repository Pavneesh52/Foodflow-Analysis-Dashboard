-- ============================================================
-- FoodFlow | 03_basic_queries.sql
-- Topics: SELECT, WHERE, GROUP BY, ORDER BY, COUNT, SUM, AVG
-- Uses the CLEAN views (run 02_clean_views.sql first).
-- Metric definitions used in this project:
--   Active user       = user with at least one clean session
--   Purchase          = an order with status 'delivered'
--   Purchasing customer = user with at least one purchase
-- ============================================================

-- B1. Headline counts
SELECT
    (SELECT COUNT(*) FROM clean_users)    AS total_users,
    (SELECT COUNT(*) FROM clean_sessions) AS total_sessions,
    (SELECT COUNT(*) FROM clean_events)   AS total_events,
    (SELECT COUNT(*) FROM clean_orders)   AS total_orders;

-- B2. Order status split
SELECT order_status, COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM clean_orders), 1) AS pct
FROM clean_orders
GROUP BY order_status;

-- B3. Events by type
SELECT event_type, COUNT(*) AS events
FROM clean_events
GROUP BY event_type
ORDER BY events DESC;

-- B4. New users per signup month
SELECT SUBSTR(signup_date, 1, 7) AS signup_month, COUNT(*) AS new_users
FROM clean_users
GROUP BY signup_month
ORDER BY signup_month;

-- B5. Users by acquisition channel
SELECT acquisition_channel, COUNT(*) AS users,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM clean_users), 1) AS pct
FROM clean_users
GROUP BY acquisition_channel
ORDER BY users DESC;

-- B6. Users by device
SELECT device, COUNT(*) AS users
FROM clean_users
GROUP BY device
ORDER BY users DESC;

-- B7. Average order value and delivery fee (delivered orders only)
SELECT ROUND(AVG(order_value), 2)  AS avg_order_value,
       ROUND(AVG(delivery_fee), 2) AS avg_delivery_fee,
       ROUND(SUM(order_value), 2)  AS delivered_order_value
FROM clean_orders
WHERE order_status = 'delivered';

-- B8. Orders and value by month (delivered only)
SELECT SUBSTR(order_date, 1, 7) AS month,
       COUNT(*)                  AS orders,
       ROUND(SUM(order_value), 0) AS order_value
FROM clean_orders
WHERE order_status = 'delivered'
GROUP BY month
ORDER BY month;

-- B9. Sessions per active user (engagement depth)
SELECT ROUND(1.0 * COUNT(*) / COUNT(DISTINCT user_id), 2) AS sessions_per_active_user
FROM clean_sessions;
