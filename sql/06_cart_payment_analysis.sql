-- ============================================================
-- FoodFlow | 06_cart_payment_analysis.sql
-- Business questions: How many carts are abandoned? How often do payments fail,
-- for which method / month / reason, and how many failures are recovered?
-- ============================================================

-- C1. Cart abandonment (session-level): carts that never became a payment
WITH carts AS (SELECT DISTINCT session_id FROM clean_events WHERE event_type = 'add_to_cart'),
paid  AS (SELECT DISTINCT session_id FROM clean_events WHERE event_type = 'payment_completed')
SELECT COUNT(*)                                     AS sessions_with_cart,
       COUNT(p.session_id)                          AS sessions_paid,
       COUNT(*) - COUNT(p.session_id)               AS abandoned_carts,
       ROUND(100.0 * (COUNT(*) - COUNT(p.session_id)) / COUNT(*), 1) AS cart_abandonment_pct
FROM carts c
LEFT JOIN paid p ON p.session_id = c.session_id;

-- C2. Where do cart sessions leave? Cart -> checkout -> payment attempt -> paid
WITH s AS (
    SELECT session_id,
           MAX(event_type = 'add_to_cart')       AS cart,
           MAX(event_type = 'checkout_started')  AS checkout,
           MAX(event_type IN ('payment_completed', 'payment_failed')) AS attempted,
           MAX(event_type = 'payment_completed') AS paid
    FROM clean_events
    GROUP BY session_id
)
SELECT SUM(cart)                                     AS cart_sessions,
       SUM(checkout)                                 AS reached_checkout,
       SUM(attempted)                                AS attempted_payment,
       SUM(paid)                                     AS paid,
       ROUND(100.0 * (SUM(cart) - SUM(checkout)) / SUM(cart), 1)         AS left_before_checkout_pct,
       ROUND(100.0 * (SUM(checkout) - SUM(attempted)) / SUM(checkout), 1) AS left_at_checkout_pct,
       ROUND(100.0 * (SUM(attempted) - SUM(paid)) / SUM(attempted), 1)    AS failed_at_payment_pct
FROM s;

-- C3. Overall payment success rate (attempts, not sessions)
SELECT SUM(event_type = 'payment_completed') AS successful,
       SUM(event_type = 'payment_failed')    AS failed,
       COUNT(*)                              AS attempts,
       ROUND(100.0 * SUM(event_type = 'payment_completed') / COUNT(*), 1) AS payment_success_pct
FROM clean_events
WHERE event_type IN ('payment_completed', 'payment_failed');

-- C4. Payment success rate by method
SELECT payment_method,
       COUNT(*)                                    AS attempts,
       SUM(event_type = 'payment_failed')          AS failed,
       ROUND(100.0 * SUM(event_type = 'payment_completed') / COUNT(*), 1) AS success_pct
FROM clean_events
WHERE event_type IN ('payment_completed', 'payment_failed')
GROUP BY payment_method
ORDER BY success_pct;

-- C5. Failure rate by method AND month (look for a spike)
SELECT SUBSTR(event_timestamp, 1, 7) AS month,
       payment_method,
       COUNT(*)                                          AS attempts,
       ROUND(100.0 * SUM(event_type = 'payment_failed') / COUNT(*), 1) AS failure_pct
FROM clean_events
WHERE event_type IN ('payment_completed', 'payment_failed')
GROUP BY month, payment_method
ORDER BY payment_method, month;

-- C6. Failure reasons (what is going wrong?)
SELECT failure_reason, COUNT(*) AS failures,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM clean_events WHERE event_type = 'payment_failed'), 1) AS pct
FROM clean_events
WHERE event_type = 'payment_failed'
GROUP BY failure_reason
ORDER BY failures DESC;

-- C7. Failure reasons for ONE method-month: change the values to investigate a spike
SELECT failure_reason, COUNT(*) AS failures
FROM clean_events
WHERE event_type = 'payment_failed'
  AND payment_method = 'card'
  AND SUBSTR(event_timestamp, 1, 7) = '2025-03'
GROUP BY failure_reason
ORDER BY failures DESC;

-- C8. Retry recovery: of sessions with a failed payment, how many still paid?
WITH failed_sessions AS (SELECT DISTINCT session_id FROM clean_events WHERE event_type = 'payment_failed'),
paid AS (SELECT DISTINCT session_id FROM clean_events WHERE event_type = 'payment_completed')
SELECT COUNT(*)                         AS sessions_with_failure,
       COUNT(p.session_id)              AS recovered_after_retry,
       ROUND(100.0 * COUNT(p.session_id) / COUNT(*), 1) AS recovery_pct,
       COUNT(*) - COUNT(p.session_id)   AS lost_after_failure
FROM failed_sessions f
LEFT JOIN paid p ON p.session_id = f.session_id;

-- C9. Cancelled orders by payment method (is COD cancelled more?)
SELECT payment_method,
       COUNT(*) AS orders,
       SUM(order_status = 'cancelled') AS cancelled,
       ROUND(100.0 * SUM(order_status = 'cancelled') / COUNT(*), 1) AS cancel_pct
FROM clean_orders
GROUP BY payment_method
ORDER BY cancel_pct DESC;
