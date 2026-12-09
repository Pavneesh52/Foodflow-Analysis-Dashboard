-- ============================================================
-- FoodFlow | 01_data_quality_checks.sql
-- Business question: Can we trust this data before we report metrics?
-- Run each query on its own (select it, press Ctrl+Return in DB4S).
-- Record every result in your data-quality log (docs / Excel "Data_Quality" sheet).
-- NOTE: a blank CSV cell may import as NULL or as '' depending on the
-- importer, so blank checks test for both.
-- ============================================================

-- Q1. Row counts per table (write these down: they are your "raw totals")
SELECT 'users'    AS table_name, COUNT(*) AS row_count FROM users
UNION ALL SELECT 'sessions', COUNT(*) FROM sessions
UNION ALL SELECT 'events',   COUNT(*) FROM events
UNION ALL SELECT 'orders',   COUNT(*) FROM orders;

-- Q2. Users with missing city or acquisition channel
SELECT
    SUM(CASE WHEN city IS NULL OR TRIM(city) = '' THEN 1 ELSE 0 END)                 AS missing_city,
    SUM(CASE WHEN acquisition_channel IS NULL OR TRIM(acquisition_channel) = '' THEN 1 ELSE 0 END) AS missing_channel,
    COUNT(*) AS total_users
FROM users;

-- Q3. Duplicate events (same session, user, type and timestamp, but different event_id)
SELECT session_id, user_id, event_type, event_timestamp, COUNT(*) AS copies
FROM events
GROUP BY session_id, user_id, event_type, event_timestamp
HAVING COUNT(*) > 1
ORDER BY copies DESC
LIMIT 20;

-- Q3b. How many extra (duplicate) rows are there in total?
SELECT COUNT(*) AS duplicate_rows
FROM (
    SELECT ROW_NUMBER() OVER (
               PARTITION BY session_id, user_id, event_type, event_timestamp
               ORDER BY event_id) AS rn
    FROM events
)
WHERE rn > 1;

-- Q4. Orphan IDs (rows that point to a user that does not exist)
SELECT 'events'   AS table_name, COUNT(*) AS orphan_rows FROM events   WHERE user_id NOT IN (SELECT user_id FROM users)
UNION ALL
SELECT 'sessions', COUNT(*) FROM sessions WHERE user_id NOT IN (SELECT user_id FROM users)
UNION ALL
SELECT 'orders',   COUNT(*) FROM orders   WHERE user_id NOT IN (SELECT user_id FROM users);

-- Q4b. Events that point to a session that does not exist
SELECT COUNT(*) AS events_without_session
FROM events
WHERE session_id NOT IN (SELECT session_id FROM sessions);

-- Q5. Timestamps outside the data window (data covers 2025-01-01 to 2025-06-30)
SELECT COUNT(*) AS events_outside_window
FROM events
WHERE event_timestamp > '2025-06-30 23:59:59' OR event_timestamp < '2025-01-01';

-- Q5b. Sessions that start BEFORE the user signed up
SELECT COUNT(*) AS sessions_before_signup
FROM sessions s
JOIN users u ON u.user_id = s.user_id
WHERE DATE(s.session_start) < u.signup_date;

-- Q6. Orders with missing, zero or negative value
SELECT COUNT(*) AS invalid_order_value
FROM orders
WHERE order_value IS NULL OR CAST(order_value AS REAL) <= 0;

-- Q7. Order status values (look for casing differences and unexpected values)
SELECT order_status, COUNT(*) AS orders
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- Q8. Event types (look for unexpected values)
SELECT event_type, COUNT(*) AS events
FROM events
GROUP BY event_type
ORDER BY events DESC;

-- Q9. Payment completed events that have NO matching order row
SELECT COUNT(*) AS payments_without_order
FROM events e
WHERE e.event_type = 'payment_completed'
  AND e.session_id NOT IN (SELECT session_id FROM orders);
