-- =============================================================
-- Warm-up Set D · Growth patterns, LEAD, ROW_NUMBER / RANK · Olist (PostgreSQL)
-- Written by me as SQL practice.
-- =============================================================

-- -------------------------------------------------------------
-- Part 1 · Month-over-month patterns (CTE + LAG / LEAD)
-- -------------------------------------------------------------

-- D1. Monthly revenue growth % (delivered orders, price + freight)
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
           SUM(oi.price + oi.freight_value)                AS revenue
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY order_month
),
with_prev AS (
    SELECT order_month,
           revenue,
           LAG(revenue) OVER (ORDER BY order_month) AS prev_revenue
    FROM monthly
)
SELECT order_month,
       ROUND(revenue, 2)      AS revenue,
       ROUND(prev_revenue, 2) AS prev_revenue,
       ROUND(100 * (revenue - prev_revenue) / NULLIF(prev_revenue, 0), 1) AS growth_pct
FROM with_prev
ORDER BY order_month;
-- Note: growth % = (new - old) / old * 100. NULLIF turns a zero divisor into NULL,
-- so the query returns NULL instead of failing with "division by zero".

-- D2. Monthly order count growth %
WITH monthly AS (
    SELECT DATE_TRUNC('month', order_purchase_timestamp) AS order_month,
           COUNT(*)                                       AS order_count
    FROM orders
    WHERE order_status = 'delivered'
    GROUP BY order_month
),
prev_monthly AS (
    SELECT order_month,
           order_count,
           LAG(order_count) OVER (ORDER BY order_month) AS prev_order_count
    FROM monthly
)
SELECT order_month,
       order_count,
       prev_order_count,
       ROUND(100.0 * (order_count - prev_order_count) / NULLIF(prev_order_count, 0), 1) AS growth_pct
FROM prev_monthly
ORDER BY order_month;
-- Note: COUNT returns an integer and integer / integer drops the decimals (7 / 2 = 3).
-- 100.0 makes the whole expression numeric. No JOIN, so no DISTINCT needed.

-- D3. Monthly average review score and change vs previous month
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
           AVG(orev.review_score)                          AS avg_score
    FROM order_reviews orev
    JOIN orders o ON orev.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY order_month
),
prev_monthly AS (
    SELECT order_month,
           avg_score,
           LAG(avg_score) OVER (ORDER BY order_month) AS prev_avg_score
    FROM monthly
)
SELECT order_month,
       ROUND(avg_score, 2)                  AS avg_score,
       ROUND(prev_avg_score, 2)             AS prev_avg_score,
       ROUND(avg_score - prev_avg_score, 2) AS score_change
FROM prev_monthly
ORDER BY order_month;
-- Note: a row-level calculation needs no SUM / GROUP BY. Aggregates collapse rows,
-- window functions keep them.

-- D4. Monthly revenue with next month's revenue
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
           ROUND(SUM(oi.price + oi.freight_value), 2)      AS revenue
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY order_month
)
SELECT order_month,
       revenue,
       LEAD(revenue) OVER (ORDER BY order_month) AS next_revenue
FROM monthly
ORDER BY order_month;
-- Note: LAG leaves the first row NULL, LEAD leaves the last row NULL.
-- Without the 'delivered' filter Sep–Oct 2018 appear with almost no revenue.

-- -------------------------------------------------------------
-- Part 2 · ROW_NUMBER / RANK / DENSE_RANK
-- -------------------------------------------------------------

-- D5. Number each customer's orders in time order (1 = first order)
SELECT c.customer_unique_id,
       o.order_id,
       o.order_purchase_timestamp,
       ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                          ORDER BY o.order_purchase_timestamp) AS order_number
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
ORDER BY c.customer_unique_id, o.order_purchase_timestamp;
-- Note: customer_id is new for every order in Olist; customer_unique_id is the person.
-- Ordering by order_id would be random (hash), so "first" must come from the timestamp.

-- D6. Top 3 categories by revenue in each year (2017, 2018)
WITH yearly AS (
    SELECT EXTRACT(YEAR FROM o.order_purchase_timestamp) AS order_year,
           ct.product_category_name_english             AS category,
           SUM(oi.price + oi.freight_value)             AS revenue
    FROM orders o
    JOIN order_items oi          ON o.order_id = oi.order_id
    JOIN products p              ON oi.product_id = p.product_id
    JOIN category_translation ct ON p.product_category_name = ct.product_category_name
    WHERE o.order_status = 'delivered'
      AND EXTRACT(YEAR FROM o.order_purchase_timestamp) IN (2017, 2018)
    GROUP BY order_year, category
),
ranked AS (
    SELECT order_year,
           category,
           revenue,
           RANK() OVER (PARTITION BY order_year ORDER BY revenue DESC) AS revenue_rank
    FROM yearly
)
SELECT order_year, category, ROUND(revenue, 2) AS revenue, revenue_rank
FROM ranked
WHERE revenue_rank <= 3
ORDER BY order_year, revenue_rank;
-- Note: WHERE runs before SELECT, so a window result can only be filtered one level up
-- (CTE). LIMIT 3 would give the top 3 of the whole table, not of each year.

-- D7. ROW_NUMBER vs RANK vs DENSE_RANK (categories by product count)
WITH category_counts AS (
    SELECT ct.product_category_name_english AS category,
           COUNT(*)                         AS product_count
    FROM products p
    JOIN category_translation ct ON p.product_category_name = ct.product_category_name
    GROUP BY category
)
SELECT category,
       product_count,
       ROW_NUMBER() OVER (ORDER BY product_count DESC) AS row_num,
       RANK()       OVER (ORDER BY product_count DESC) AS rnk,
       DENSE_RANK() OVER (ORDER BY product_count DESC) AS dense_rnk
FROM category_counts
ORDER BY product_count DESC;
-- Note on ties (two categories with the same count at position 61):
--   ROW_NUMBER: 61, 62, 63  -> always unique, ties broken arbitrarily
--   RANK:       61, 61, 63  -> ties share a rank, the next rank skips
--   DENSE_RANK: 61, 61, 62  -> ties share a rank, no gaps
-- Use ROW_NUMBER to pick exactly one row per group (e.g. first order),
-- RANK for "top N" where ties should count as positions (competition style),
-- DENSE_RANK for "top N distinct values" (e.g. 2nd highest price).
