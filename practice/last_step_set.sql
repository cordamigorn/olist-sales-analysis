-- =============================================================
-- Last Step Set · Percentages, GROUP BY, aggregates of aggregates
-- Olist (PostgreSQL) · Solved as SQL practice, with hints.
--
-- Delivered order = order_status = 'delivered'
-- Revenue = price + freight_value
-- =============================================================

-- Q1. How many delivered orders arrived early, and what share is that?
--     Orders with no delivery date are left out.
WITH wout_per AS (
    SELECT COUNT(*) AS total_orders,
           COUNT(*) FILTER (WHERE (order_estimated_delivery_date::date - order_delivered_customer_date::date) > 0) AS early_orders
    FROM orders
    WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
)
SELECT total_orders, early_orders,
       ROUND(early_orders * 100.0 / total_orders, 2) AS early_pct
FROM wout_per;
-- Result: 96,470 · 88,644 · 91.89


-- Q2. What is the average revenue per delivered order?
--     AVG(price + freight_value) gives the average per ITEM (139.93),
--     because an order has one row per item.
SELECT ROUND(SUM(oi.price + oi.freight_value) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
WHERE order_status = 'delivered';
-- Result: 159.83


-- Q3. What share of credit card payments is split into 2+ installments?
--     WHERE sets the whole (card payments), FILTER picks the part.
SELECT ROUND(COUNT(*) FILTER (WHERE payment_installments >= 2) * 100.0 / COUNT(*), 1) AS split_pct
FROM orders o
JOIN order_payments op ON o.order_id = op.order_id
WHERE order_status = 'delivered' AND payment_type = 'credit_card';
-- Result: 66.8


-- Q4. What are the average and highest number of delivered orders per customer?
--     Count per customer first, then aggregate the counts.
WITH cust_orders AS (
    SELECT c.customer_unique_id, COUNT(order_id) AS order_count
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT COUNT(customer_unique_id)  AS total_customers,
       ROUND(AVG(order_count), 2) AS avg_orders,
       MAX(order_count)           AS max_orders
FROM cust_orders;
-- Result: 93,358 · 1.03 · 15


-- Q5. What share of late orders gets a low score, compared with all others?
--     Low score = average review score of 2 or less.
--     Scores are averaged per order first: some orders have several reviews.
WITH scored AS (
    SELECT order_id, AVG(review_score) AS avg_score
    FROM order_reviews
    GROUP BY order_id
),
labeled AS (
    SELECT order_id,
           CASE
               WHEN (order_estimated_delivery_date::date - order_delivered_customer_date::date < 0) THEN 'late'
               ELSE 'not late'
           END AS delivery_group
    FROM orders
    WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
)
SELECT delivery_group,
       COUNT(*) AS order_count,
       ROUND(COUNT(avg_score) FILTER (WHERE avg_score <= 2) * 100.0 / COUNT(*), 1) AS low_score_pct
FROM scored s
JOIN labeled l ON s.order_id = l.order_id
GROUP BY delivery_group
ORDER BY low_score_pct DESC;
-- Result: late     6,381 orders · 62.4%
--         not late 89,443 orders · 9.2%


-- Q6. How much of the revenue comes from repeat and one-time customers?
--     SUM(SUM(revenue)) OVER () = total revenue of both groups.
WITH order_rev AS (
    SELECT o.order_id, SUM(oi.price + oi.freight_value) AS revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE order_status = 'delivered'
    GROUP BY o.order_id
),
cust AS (
    SELECT c.customer_unique_id,
           COUNT(o.order_id) AS order_count,
           SUM(orev.revenue) AS revenue
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_rev orev ON o.order_id = orev.order_id
    GROUP BY c.customer_unique_id
)
SELECT CASE
           WHEN order_count >= 2 THEN 'repeat'
           ELSE 'one-time'
       END AS customer_type,
       COUNT(customer_unique_id) AS customer_count,
       ROUND(SUM(revenue) * 100.0 / SUM(SUM(revenue)) OVER (), 1) AS pct_of_revenue
FROM cust
GROUP BY customer_type
ORDER BY pct_of_revenue DESC;
-- Result: one-time 90,557 customers · 94.4%
--         repeat    2,801 customers · 5.6%
