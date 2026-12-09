-- ============================================================
-- FoodFlow | 05_funnel_analysis.sql
-- Business question: WHERE are users dropping off?
-- Stages: app_open -> restaurant_view -> add_to_cart -> checkout_started -> payment_completed
-- Topics: conditional aggregation, CTEs, window functions (LAG, FIRST_VALUE)
-- ============================================================

-- F1. SESSION-level funnel with step conversion and drop-off
WITH stages AS (
    SELECT 1 AS step, 'App open'           AS stage, COUNT(DISTINCT session_id) AS n FROM clean_events WHERE event_type = 'app_open'
    UNION ALL
    SELECT 2, 'Restaurant view',   COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'restaurant_view'
    UNION ALL
    SELECT 3, 'Add to cart',       COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'add_to_cart'
    UNION ALL
    SELECT 4, 'Checkout started',  COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'checkout_started'
    UNION ALL
    SELECT 5, 'Payment completed', COUNT(DISTINCT session_id) FROM clean_events WHERE event_type = 'payment_completed'
)
SELECT step, stage, n AS sessions,
       ROUND(100.0 * n / FIRST_VALUE(n) OVER (ORDER BY step), 1)                    AS pct_of_app_opens,
       ROUND(100.0 * n / LAG(n) OVER (ORDER BY step), 1)                            AS step_conversion_pct,
       ROUND(100.0 * (LAG(n) OVER (ORDER BY step) - n) / LAG(n) OVER (ORDER BY step), 1) AS drop_off_pct
FROM stages
ORDER BY step;

-- F2. USER-level funnel (a user counts once if they EVER reached the stage)
WITH user_stage AS (
    SELECT user_id,
           MAX(event_type = 'app_open')          AS s1,
           MAX(event_type = 'restaurant_view')   AS s2,
           MAX(event_type = 'add_to_cart')       AS s3,
           MAX(event_type = 'checkout_started')  AS s4,
           MAX(event_type = 'payment_completed') AS s5
    FROM clean_events
    GROUP BY user_id
),
stages AS (
    SELECT 1 AS step, 'App open'           AS stage, SUM(s1) AS n FROM user_stage
    UNION ALL SELECT 2, 'Restaurant view',   SUM(s2) FROM user_stage
    UNION ALL SELECT 3, 'Add to cart',       SUM(s3) FROM user_stage
    UNION ALL SELECT 4, 'Checkout started',  SUM(s4) FROM user_stage
    UNION ALL SELECT 5, 'Payment completed', SUM(s5) FROM user_stage
)
SELECT step, stage, n AS users,
       ROUND(100.0 * n / FIRST_VALUE(n) OVER (ORDER BY step), 1) AS pct_of_app_opens,
       ROUND(100.0 * (LAG(n) OVER (ORDER BY step) - n) / LAG(n) OVER (ORDER BY step), 1) AS drop_off_pct
FROM stages
ORDER BY step;

-- F3. Overall app-to-purchase conversion (users)
SELECT COUNT(DISTINCT user_id) AS app_open_users,
       COUNT(DISTINCT CASE WHEN event_type = 'payment_completed' THEN user_id END) AS paying_users,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN event_type = 'payment_completed' THEN user_id END)
             / COUNT(DISTINCT user_id), 1) AS app_to_purchase_pct
FROM clean_events;

-- F4. Session-level funnel by DEVICE (is one platform converting worse?)
SELECT s.device,
       COUNT(DISTINCT CASE WHEN e.event_type = 'app_open'          THEN e.session_id END) AS app_open,
       COUNT(DISTINCT CASE WHEN e.event_type = 'restaurant_view'   THEN e.session_id END) AS restaurant_view,
       COUNT(DISTINCT CASE WHEN e.event_type = 'add_to_cart'       THEN e.session_id END) AS add_to_cart,
       COUNT(DISTINCT CASE WHEN e.event_type = 'checkout_started'  THEN e.session_id END) AS checkout_started,
       COUNT(DISTINCT CASE WHEN e.event_type = 'payment_completed' THEN e.session_id END) AS payment_completed,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN e.event_type = 'payment_completed' THEN e.session_id END)
             / COUNT(DISTINCT CASE WHEN e.event_type = 'app_open' THEN e.session_id END), 1) AS session_conversion_pct
FROM clean_events e
JOIN clean_sessions s ON s.session_id = e.session_id
GROUP BY s.device
ORDER BY session_conversion_pct DESC;

-- F5. Session-level funnel by ACQUISITION CHANNEL
SELECT u.acquisition_channel,
       COUNT(DISTINCT CASE WHEN e.event_type = 'app_open'          THEN e.session_id END) AS app_open,
       COUNT(DISTINCT CASE WHEN e.event_type = 'add_to_cart'       THEN e.session_id END) AS add_to_cart,
       COUNT(DISTINCT CASE WHEN e.event_type = 'payment_completed' THEN e.session_id END) AS payment_completed,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN e.event_type = 'payment_completed' THEN e.session_id END)
             / COUNT(DISTINCT CASE WHEN e.event_type = 'app_open' THEN e.session_id END), 1) AS session_conversion_pct
FROM clean_events e
JOIN clean_users u ON u.user_id = e.user_id
GROUP BY u.acquisition_channel
ORDER BY session_conversion_pct DESC;

-- F6. Session-level funnel by MONTH (is the drop-off consistent over time?)
SELECT SUBSTR(event_timestamp, 1, 7) AS month,
       COUNT(DISTINCT CASE WHEN event_type = 'app_open'          THEN session_id END) AS app_open,
       COUNT(DISTINCT CASE WHEN event_type = 'add_to_cart'       THEN session_id END) AS add_to_cart,
       COUNT(DISTINCT CASE WHEN event_type = 'checkout_started'  THEN session_id END) AS checkout_started,
       COUNT(DISTINCT CASE WHEN event_type = 'payment_completed' THEN session_id END) AS payment_completed,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN event_type = 'payment_completed' THEN session_id END)
             / COUNT(DISTINCT CASE WHEN event_type = 'checkout_started' THEN session_id END), 1) AS checkout_to_paid_pct
FROM clean_events
GROUP BY month
ORDER BY month;

-- F7. First session vs repeat sessions: conversion by session number
WITH numbered AS (
    SELECT session_id, user_id,
           ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY session_start) AS session_no
    FROM clean_sessions
),
paid AS (
    SELECT DISTINCT session_id FROM clean_events WHERE event_type = 'payment_completed'
)
SELECT CASE WHEN n.session_no = 1 THEN 'First session' ELSE 'Repeat session' END AS session_type,
       COUNT(*)                                   AS sessions,
       COUNT(p.session_id)                        AS sessions_with_payment,
       ROUND(100.0 * COUNT(p.session_id) / COUNT(*), 1) AS conversion_pct
FROM numbered n
LEFT JOIN paid p ON p.session_id = n.session_id
GROUP BY session_type;
