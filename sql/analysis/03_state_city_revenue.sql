/* =====================================================================
   Analysis 3 · Revenue by State and City · Olist (PostgreSQL)
   Solutions written by me as SQL practice.

   Revenue (same as Analyses 1–2): price + freight_value of each order
   item, counted only for orders with order_status = 'delivered'.
   Location = the CUSTOMER's state and city (customers table).
   The geolocation table is not used: it has several rows per zip code
   prefix, so joining it would multiply order rows and inflate revenue.
   ===================================================================== */


/* ---------------------------------------------------------------------
   Problem 3.1 · Revenue by State                                 (Easy)
   ---------------------------------------------------------------------
   For each customer state, return the number of delivered orders
   (each order counted once) and total revenue rounded to 2 decimals,
   ordered by revenue descending.
   --------------------------------------------------------------------- */
SELECT  c.customer_state                         AS state,
        COUNT(DISTINCT o.order_id)               AS order_count,
        ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
FROM    order_items oi
        JOIN orders o    ON oi.order_id = o.order_id
        JOIN customers c ON o.customer_id = c.customer_id
WHERE   o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC;

-- Result: SP leads with 40,501 orders and 5.77M BRL, followed by
-- RJ (2.06M) and MG (1.82M).


/* ---------------------------------------------------------------------
   Problem 3.2 · Top 10 Cities                                  (Medium)
   ---------------------------------------------------------------------
   Rank cities by total revenue with RANK() (1 = highest) and return
   city_rank, city, state, revenue for the top 10. Cities with the same
   name in different states are different cities, so the grouping uses
   both city and state.
   --------------------------------------------------------------------- */
WITH city_revenue AS (
    SELECT  c.customer_city  AS city,
            c.customer_state AS state,
            ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
    FROM    order_items oi
            JOIN orders o    ON oi.order_id = o.order_id
            JOIN customers c ON o.customer_id = c.customer_id
    WHERE   o.order_status = 'delivered'
    GROUP BY city, state
),
ranked AS (
    SELECT  RANK() OVER (ORDER BY revenue DESC) AS city_rank,
            city, state, revenue
    FROM    city_revenue
)
SELECT  city_rank, city, state, revenue
FROM    ranked
WHERE   city_rank <= 10      -- filtered outside: a window alias can't be used in WHERE
ORDER BY city_rank;

-- Result: 1. sao paulo (SP) 2.11M · 2. rio de janeiro (RJ) 1.11M ·
-- 3. belo horizonte (MG) 0.41M · 4. brasilia (DF) · 5. curitiba (PR) ·
-- 6. porto alegre (RS) ...


/* ---------------------------------------------------------------------
   Problem 3.3 · Top 3 Cities in Each State                     (Medium)
   ---------------------------------------------------------------------
   Within each state, rank cities by revenue (ranking restarts for every
   state) and return the top 3, ordered by state, then state_rank.
   --------------------------------------------------------------------- */
WITH city_revenue AS (
    SELECT  c.customer_state AS state,
            c.customer_city  AS city,
            ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
    FROM    customers c
            JOIN orders o       ON c.customer_id = o.customer_id
            JOIN order_items oi ON o.order_id = oi.order_id
    WHERE   o.order_status = 'delivered'
    GROUP BY state, city
),
ranked AS (
    SELECT  state,
            RANK() OVER (PARTITION BY state ORDER BY revenue DESC) AS state_rank,
            city, revenue
    FROM    city_revenue
)
SELECT  state, state_rank, city, revenue
FROM    ranked
WHERE   state_rank <= 3
ORDER BY state, state_rank;

-- Result (SP): 1. sao paulo 2.11M · 2. campinas 0.21M · 3. guarulhos 0.16M
-- Sanity check: about 80 rows, close to 27 states x 3.


/* ---------------------------------------------------------------------
   Problem 3.4 · State Share of Total Revenue                   (Medium)
   ---------------------------------------------------------------------
   Extend 3.1 with pct_of_total = state revenue / total revenue * 100,
   in one query and without a hard-coded total.
   --------------------------------------------------------------------- */

-- Version A: total in a separate CTE, joined to every row.
-- Lesson learned: my first version forgot the 'delivered' filter in the
-- total CTE, so the percentages summed to only ~97. Numerator and
-- denominator must use the same filter.
WITH state_revenue AS (
    SELECT  c.customer_state AS state,
            COUNT(DISTINCT o.order_id) AS order_count,
            ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
    FROM    customers c
            JOIN orders o       ON c.customer_id = o.customer_id
            JOIN order_items oi ON o.order_id = oi.order_id
    WHERE   o.order_status = 'delivered'
    GROUP BY state
),
total AS (
    SELECT  ROUND(SUM(oi.price + oi.freight_value), 2) AS total_revenue
    FROM    customers c
            JOIN orders o       ON c.customer_id = o.customer_id
            JOIN order_items oi ON o.order_id = oi.order_id
    WHERE   o.order_status = 'delivered'
)
SELECT  state, order_count, revenue,
        ROUND(revenue / total_revenue * 100, 2) AS pct_of_total
FROM    state_revenue CROSS JOIN total
ORDER BY revenue DESC;

-- Version B: window function. The total comes from the same rows as the
-- numerator, so the two filters can never differ.
WITH state_revenue AS (
    SELECT  c.customer_state AS state,
            COUNT(DISTINCT o.order_id) AS order_count,
            ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
    FROM    customers c
            JOIN orders o       ON c.customer_id = o.customer_id
            JOIN order_items oi ON o.order_id = oi.order_id
    WHERE   o.order_status = 'delivered'
    GROUP BY state
)
SELECT  state, order_count, revenue,
        ROUND(revenue / SUM(revenue) OVER () * 100, 2) AS pct_of_total
FROM    state_revenue
ORDER BY revenue DESC;

-- Result: SP and RJ together bring more than half of delivered revenue.
-- The percentages sum to about 100, not exactly 100.00, because each
-- row is rounded separately.
