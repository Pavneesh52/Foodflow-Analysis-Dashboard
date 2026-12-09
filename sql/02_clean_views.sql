-- ============================================================
-- FoodFlow | 02_clean_views.sql
-- Business question: How do we get from raw to trustworthy data,
-- and can we PROVE nothing went missing on the way?
--
-- Method: every raw row gets exactly ONE status (first matching rule wins),
-- so the status counts must add up to the raw row count (reconciliation).
-- Run the whole file once (click in the editor with nothing selected, press Ctrl+Return).
-- Re-running is safe: views are dropped first.
-- ============================================================

DROP VIEW IF EXISTS dq_event_summary;
DROP VIEW IF EXISTS dq_order_summary;
DROP VIEW IF EXISTS clean_events;
DROP VIEW IF EXISTS clean_sessions;
DROP VIEW IF EXISTS clean_orders;
DROP VIEW IF EXISTS clean_users;
DROP VIEW IF EXISTS event_dq_status;
DROP VIEW IF EXISTS session_dq_status;
DROP VIEW IF EXISTS order_dq_status;

-- ---------- SESSIONS ----------
CREATE VIEW session_dq_status AS
SELECT s.session_id, s.user_id, s.session_start, s.device,
       CASE
           WHEN s.user_id NOT IN (SELECT user_id FROM users) THEN '1 Orphan user ID'
           WHEN DATE(s.session_start) < u.signup_date        THEN '2 Session before signup'
           ELSE '3 Clean'
       END AS dq_status
FROM sessions s
LEFT JOIN users u ON u.user_id = s.user_id;

CREATE VIEW clean_sessions AS
SELECT session_id, user_id, session_start, device
FROM session_dq_status
WHERE dq_status = '3 Clean';

-- ---------- EVENTS ----------
CREATE VIEW event_dq_status AS
WITH ranked AS (
    SELECT e.*,
           ROW_NUMBER() OVER (
               PARTITION BY session_id, user_id, event_type, event_timestamp
               ORDER BY event_id) AS rn
    FROM events e
)
SELECT event_id, session_id, user_id, event_type, event_timestamp,
       restaurant_id, payment_method, failure_reason,
       CASE
           WHEN user_id NOT IN (SELECT user_id FROM users)                                  THEN '1 Orphan user ID'
           WHEN event_timestamp > '2025-06-30 23:59:59' OR event_timestamp < '2025-01-01'   THEN '2 Timestamp outside data window'
           WHEN session_id IN (SELECT session_id FROM session_dq_status
                               WHERE dq_status <> '3 Clean')                                THEN '3 Session excluded (before signup)'
           WHEN rn > 1                                                                      THEN '4 Duplicate event'
           ELSE '5 Clean'
       END AS dq_status
FROM ranked;

CREATE VIEW clean_events AS
SELECT event_id, session_id, user_id, event_type, event_timestamp,
       restaurant_id, payment_method, failure_reason
FROM event_dq_status
WHERE dq_status = '5 Clean';

CREATE VIEW dq_event_summary AS
SELECT dq_status, COUNT(*) AS row_count
FROM event_dq_status
GROUP BY dq_status;

-- ---------- ORDERS ----------
-- Status text is normalised (lower + trim) so 'DELIVERED' and 'delivered' are the same.
CREATE VIEW order_dq_status AS
SELECT order_id, user_id, session_id, order_date,
       CAST(order_value AS REAL) AS order_value,
       delivery_fee, payment_method,
       LOWER(TRIM(order_status)) AS order_status,
       CASE
           WHEN user_id NOT IN (SELECT user_id FROM users)                         THEN '1 Orphan user ID'
           WHEN order_value IS NULL OR CAST(order_value AS REAL) <= 0              THEN '2 Missing or invalid order value'
           WHEN LOWER(TRIM(order_status)) NOT IN ('delivered', 'cancelled')        THEN '3 Unexpected status'
           ELSE '4 Clean'
       END AS dq_status
FROM orders;

CREATE VIEW clean_orders AS
SELECT order_id, user_id, session_id, order_date, order_value,
       delivery_fee, payment_method, order_status
FROM order_dq_status
WHERE dq_status = '4 Clean';

CREATE VIEW dq_order_summary AS
SELECT dq_status, COUNT(*) AS row_count
FROM order_dq_status
GROUP BY dq_status;

-- ---------- USERS ----------
-- Missing city/channel are KEPT (the user is real) and labelled 'Unknown'.
CREATE VIEW clean_users AS
SELECT user_id, signup_date,
       COALESCE(NULLIF(TRIM(city), ''), 'Unknown')                 AS city,
       COALESCE(NULLIF(TRIM(acquisition_channel), ''), 'Unknown')  AS acquisition_channel,
       device
FROM users;

-- ============================================================
-- RECONCILIATION CHECKS  (run these after creating the views)
-- Each check should return reconciled = 'YES'.
-- ============================================================

-- R1. Events: raw rows = sum of all statuses
SELECT (SELECT COUNT(*) FROM events)                AS raw_rows,
       (SELECT SUM(row_count) FROM dq_event_summary) AS classified_rows,
       CASE WHEN (SELECT COUNT(*) FROM events) = (SELECT SUM(row_count) FROM dq_event_summary)
            THEN 'YES' ELSE 'NO' END                AS reconciled;

-- R2. Orders: raw rows = sum of all statuses
SELECT (SELECT COUNT(*) FROM orders)                 AS raw_rows,
       (SELECT SUM(row_count) FROM dq_order_summary) AS classified_rows,
       CASE WHEN (SELECT COUNT(*) FROM orders) = (SELECT SUM(row_count) FROM dq_order_summary)
            THEN 'YES' ELSE 'NO' END                 AS reconciled;

-- R3. Sessions: raw rows = clean + excluded
SELECT (SELECT COUNT(*) FROM sessions)                                           AS raw_rows,
       (SELECT COUNT(*) FROM clean_sessions)
         + (SELECT COUNT(*) FROM session_dq_status WHERE dq_status <> '3 Clean') AS classified_rows;

-- R4. Event status breakdown (this is your data-quality summary table)
SELECT dq_status, row_count,
       ROUND(100.0 * row_count / (SELECT SUM(row_count) FROM dq_event_summary), 2) AS pct_of_rows
FROM dq_event_summary
ORDER BY dq_status;

-- R5. Order status breakdown
SELECT dq_status, row_count,
       ROUND(100.0 * row_count / (SELECT SUM(row_count) FROM dq_order_summary), 2) AS pct_of_rows
FROM dq_order_summary
ORDER BY dq_status;

-- R6. Clean payments with no matching order (a business-rule check, not a row-count check)
SELECT COUNT(*) AS clean_payments_without_order
FROM clean_events
WHERE event_type = 'payment_completed'
  AND session_id NOT IN (SELECT session_id FROM orders);
