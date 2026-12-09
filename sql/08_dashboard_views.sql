-- ============================================================
-- FoodFlow | 08_dashboard_views.sql
-- Creates ready-made summary views for the dashboard.
-- In DB Browser: run this file, then File > Export > Table(s) as CSV file...
-- and tick the v_* views to export them for Power BI / Excel.
-- (dashboard/*.csv already contains these exports.)
-- Run AFTER 02_clean_views.sql.
-- ============================================================

DROP VIEW IF EXISTS v_kpi_summary;
DROP VIEW IF EXISTS v_daily_activity;
DROP VIEW IF EXISTS v_funnel_sessions;
DROP VIEW IF EXISTS v_monthly_summary;
DROP VIEW IF EXISTS v_payment_method_month;
DROP VIEW IF EXISTS v_channel_summary;
DROP VIEW IF EXISTS v_dq_summary;

CREATE VIEW v_kpi_summary AS
WITH per_user AS (
    SELECT user_id, COUNT(*) AS purchases
    FROM clean_orders WHERE order_status = 'delivered' GROUP BY user_id
),
sess AS (
    SELECT session_id,
           MAX(event_type = 'app_open')          AS opened,
           MAX(event_type = 'add_to_cart')       AS cart,
           MAX(event_type = 'payment_completed') AS paid
    FROM clean_events GROUP BY session_id
),
pay AS (
    SELECT SUM(event_type = 'payment_completed') AS ok, COUNT(*) AS attempts
    FROM clean_events WHERE event_type IN ('payment_completed', 'payment_failed')
)
SELECT
    (SELECT COUNT(*) FROM clean_users)                          AS total_users,
    (SELECT COUNT(DISTINCT user_id) FROM clean_sessions)        AS active_users,
    (SELECT COUNT(*) FROM clean_sessions)                       AS total_sessions,
    (SELECT COUNT(*) FROM clean_orders WHERE order_status = 'delivered') AS delivered_orders,
    ROUND(100.0 * SUM(sess.paid) / SUM(sess.opened), 1)         AS session_conversion_pct,
    ROUND(100.0 * (SUM(sess.cart) - SUM(sess.cart * sess.paid)) / SUM(sess.cart), 1) AS cart_abandonment_pct,
    ROUND(100.0 * (SELECT ok FROM pay) / (SELECT attempts FROM pay), 1) AS payment_success_pct,
    (SELECT COUNT(*) FROM per_user)                             AS purchasing_customers,
    (SELECT SUM(purchases > 1) FROM per_user)                   AS repeat_customers,
    ROUND(100.0 * (SELECT SUM(purchases > 1) FROM per_user) / (SELECT COUNT(*) FROM per_user), 1) AS repeat_purchase_rate_pct,
    (SELECT ROUND(AVG(order_value), 2) FROM clean_orders WHERE order_status = 'delivered') AS avg_order_value
FROM sess;

CREATE VIEW v_daily_activity AS
SELECT DATE(s.session_start) AS day,
       COUNT(DISTINCT s.user_id) AS dau,
       COUNT(*)                  AS sessions,
       (SELECT COUNT(*) FROM clean_orders o
         WHERE o.order_status = 'delivered' AND DATE(o.order_date) = DATE(s.session_start)) AS delivered_orders
FROM clean_sessions s
GROUP BY DATE(s.session_start);

CREATE VIEW v_funnel_sessions AS
SELECT 1 AS step, 'App open'           AS stage, COUNT(DISTINCT session_id) AS sessions FROM clean_events WHERE event_type = 'app_open'
UNION ALL SELECT 2, 'Restaurant view',   COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'restaurant_view'
UNION ALL SELECT 3, 'Add to cart',       COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'add_to_cart'
UNION ALL SELECT 4, 'Checkout started',  COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'checkout_started'
UNION ALL SELECT 5, 'Payment completed', COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'payment_completed';

CREATE VIEW v_monthly_summary AS
SELECT SUBSTR(s.session_start, 1, 7) AS month,
       COUNT(DISTINCT s.user_id)     AS monthly_active_users,
       (SELECT COUNT(*) FROM clean_orders o
         WHERE o.order_status = 'delivered' AND SUBSTR(o.order_date, 1, 7) = SUBSTR(s.session_start, 1, 7)) AS delivered_orders,
       (SELECT ROUND(SUM(order_value), 0) FROM clean_orders o
         WHERE o.order_status = 'delivered' AND SUBSTR(o.order_date, 1, 7) = SUBSTR(s.session_start, 1, 7)) AS order_value
FROM clean_sessions s
GROUP BY SUBSTR(s.session_start, 1, 7);

CREATE VIEW v_payment_method_month AS
SELECT SUBSTR(event_timestamp, 1, 7) AS month,
       payment_method,
       COUNT(*)                                   AS attempts,
       SUM(event_type = 'payment_failed')         AS failed,
       ROUND(100.0 * SUM(event_type = 'payment_failed') / COUNT(*), 1) AS failure_pct
FROM clean_events
WHERE event_type IN ('payment_completed', 'payment_failed')
GROUP BY SUBSTR(event_timestamp, 1, 7), payment_method;

CREATE VIEW v_channel_summary AS
SELECT u.acquisition_channel,
       COUNT(*)         AS users,
       COUNT(b.user_id) AS purchasers,
       ROUND(100.0 * COUNT(b.user_id) / COUNT(*), 1) AS purchaser_pct
FROM clean_users u
LEFT JOIN (SELECT DISTINCT user_id FROM clean_orders WHERE order_status = 'delivered') b
       ON b.user_id = u.user_id
GROUP BY u.acquisition_channel;

CREATE VIEW v_dq_summary AS
SELECT 'events' AS dataset, dq_status AS status, row_count FROM dq_event_summary
UNION ALL
SELECT 'orders', dq_status, row_count FROM dq_order_summary
UNION ALL
SELECT 'sessions', dq_status, COUNT(*) FROM session_dq_status GROUP BY dq_status;
