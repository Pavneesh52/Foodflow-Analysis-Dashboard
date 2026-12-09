-- ============================================================
-- FoodFlow | 07_retention_analysis.sql
-- Business question: Do customers come back?
-- Definitions: purchase = delivered order; purchasing customer = user with >= 1 purchase.
-- Topics: CTEs, window functions, date arithmetic with strftime / julianday.
-- ============================================================

-- T1. Purchasing customers, repeat customers and repeat purchase rate
WITH per_user AS (
    SELECT user_id, COUNT(*) AS purchases
    FROM clean_orders
    WHERE order_status = 'delivered'
    GROUP BY user_id
)
SELECT COUNT(*)                                   AS purchasing_customers,
       SUM(purchases > 1)                         AS repeat_customers,
       ROUND(100.0 * SUM(purchases > 1) / COUNT(*), 1) AS repeat_purchase_rate_pct,
       ROUND(1.0 * SUM(purchases) / COUNT(*), 2)  AS avg_orders_per_customer
FROM per_user;

-- T2. How many users bought 1, 2, 3 ... times?
WITH per_user AS (
    SELECT user_id, COUNT(*) AS purchases
    FROM clean_orders WHERE order_status = 'delivered'
    GROUP BY user_id
)
SELECT CASE WHEN purchases >= 5 THEN '5+' ELSE CAST(purchases AS TEXT) END AS purchases_bucket,
       COUNT(*) AS customers
FROM per_user
GROUP BY purchases_bucket
ORDER BY purchases_bucket;

-- T3. What share of REGISTERED users ever bought?
SELECT COUNT(*) AS registered_users,
       COUNT(DISTINCT o.user_id) AS purchasers,
       ROUND(100.0 * COUNT(DISTINCT o.user_id) / COUNT(*), 1) AS ever_purchased_pct
FROM clean_users u
LEFT JOIN clean_orders o ON o.user_id = u.user_id AND o.order_status = 'delivered';

-- T4. First-order conversion within 7 days of signup
--     (only users who signed up at least 7 days before the end of the data)
WITH first_order AS (
    SELECT user_id, MIN(order_date) AS first_order_date
    FROM clean_orders WHERE order_status = 'delivered'
    GROUP BY user_id
),
eligible AS (
    SELECT u.user_id, u.signup_date, f.first_order_date
    FROM clean_users u
    LEFT JOIN first_order f ON f.user_id = u.user_id
    WHERE u.signup_date <= '2025-06-23'
)
SELECT COUNT(*) AS eligible_users,
       SUM(first_order_date IS NOT NULL
           AND julianday(DATE(first_order_date)) - julianday(signup_date) <= 7) AS ordered_within_7_days,
       ROUND(100.0 * SUM(first_order_date IS NOT NULL
           AND julianday(DATE(first_order_date)) - julianday(signup_date) <= 7) / COUNT(*), 1) AS first_order_conv_7d_pct
FROM eligible;

-- T5. Repeat within 30 days of first order
--     (customers whose first order was at least 30 days before the end of the data)
WITH ranked AS (
    SELECT user_id, order_date,
           ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY order_date) AS rn
    FROM clean_orders WHERE order_status = 'delivered'
),
first_o  AS (SELECT user_id, order_date AS d1 FROM ranked WHERE rn = 1),
second_o AS (SELECT user_id, order_date AS d2 FROM ranked WHERE rn = 2)
SELECT COUNT(*) AS customers_eligible,
       SUM(s.d2 IS NOT NULL AND julianday(s.d2) - julianday(f.d1) <= 30) AS repeated_within_30d,
       ROUND(100.0 * SUM(s.d2 IS NOT NULL AND julianday(s.d2) - julianday(f.d1) <= 30) / COUNT(*), 1) AS repeat_30d_pct
FROM first_o f
LEFT JOIN second_o s ON s.user_id = f.user_id
WHERE DATE(f.d1) <= '2025-05-31';

-- T6. Monthly active users (MAU) and monthly purchasers
SELECT SUBSTR(s.session_start, 1, 7) AS month,
       COUNT(DISTINCT s.user_id)     AS monthly_active_users,
       (SELECT COUNT(DISTINCT o.user_id) FROM clean_orders o
         WHERE o.order_status = 'delivered'
           AND SUBSTR(o.order_date, 1, 7) = SUBSTR(s.session_start, 1, 7)) AS monthly_purchasers
FROM clean_sessions s
GROUP BY month
ORDER BY month;

-- T7. Daily active users (DAU): last 14 days of data
SELECT DATE(session_start) AS day, COUNT(DISTINCT user_id) AS dau
FROM clean_sessions
GROUP BY day
ORDER BY day DESC
LIMIT 14;

-- T8. Stickiness: average DAU divided by MAU, by month
WITH daily AS (
    SELECT DATE(session_start) AS day, COUNT(DISTINCT user_id) AS dau
    FROM clean_sessions GROUP BY day
),
monthly AS (
    SELECT SUBSTR(session_start, 1, 7) AS month, COUNT(DISTINCT user_id) AS mau
    FROM clean_sessions GROUP BY month
)
SELECT m.month, m.mau,
       ROUND(AVG(d.dau), 1)                  AS avg_dau,
       ROUND(100.0 * AVG(d.dau) / m.mau, 1)  AS stickiness_pct
FROM monthly m
JOIN daily d ON SUBSTR(d.day, 1, 7) = m.month
GROUP BY m.month, m.mau
ORDER BY m.month;

-- T9. Returning vs new buyers each month
WITH first_order AS (
    SELECT user_id, MIN(SUBSTR(order_date, 1, 7)) AS first_month
    FROM clean_orders WHERE order_status = 'delivered'
    GROUP BY user_id
)
SELECT SUBSTR(o.order_date, 1, 7) AS month,
       COUNT(DISTINCT CASE WHEN SUBSTR(o.order_date, 1, 7) = f.first_month THEN o.user_id END) AS new_buyers,
       COUNT(DISTINCT CASE WHEN SUBSTR(o.order_date, 1, 7) > f.first_month THEN o.user_id END) AS returning_buyers
FROM clean_orders o
JOIN first_order f ON f.user_id = o.user_id
WHERE o.order_status = 'delivered'
GROUP BY month
ORDER BY month;

-- T10. Signup-cohort retention: buyers by months since signup
WITH buys AS (
    SELECT DISTINCT o.user_id,
           (CAST(STRFTIME('%Y', o.order_date) AS INT) * 12 + CAST(STRFTIME('%m', o.order_date) AS INT))
         - (CAST(STRFTIME('%Y', u.signup_date) AS INT) * 12 + CAST(STRFTIME('%m', u.signup_date) AS INT)) AS month_offset
    FROM clean_orders o
    JOIN clean_users u ON u.user_id = o.user_id
    WHERE o.order_status = 'delivered'
),
cohort AS (
    SELECT user_id, SUBSTR(signup_date, 1, 7) AS cohort_month FROM clean_users
),
sizes AS (SELECT cohort_month, COUNT(*) AS cohort_size FROM cohort GROUP BY cohort_month)
SELECT c.cohort_month, sz.cohort_size,
       COUNT(DISTINCT CASE WHEN b.month_offset = 0 THEN b.user_id END) AS m0_buyers,
       COUNT(DISTINCT CASE WHEN b.month_offset = 1 THEN b.user_id END) AS m1_buyers,
       COUNT(DISTINCT CASE WHEN b.month_offset = 2 THEN b.user_id END) AS m2_buyers,
       COUNT(DISTINCT CASE WHEN b.month_offset = 3 THEN b.user_id END) AS m3_buyers
FROM cohort c
JOIN sizes sz ON sz.cohort_month = c.cohort_month
LEFT JOIN buys b ON b.user_id = c.user_id
GROUP BY c.cohort_month, sz.cohort_size
ORDER BY c.cohort_month;
-- Later cohorts have fewer observable months: blank/zero in recent months means "not yet observed", not "lost".
