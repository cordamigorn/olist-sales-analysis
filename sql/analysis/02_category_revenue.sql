/* =====================================================================
   Analysis 2 · Revenue by Product Category · Olist (PostgreSQL)
   Solutions written by me as SQL practice, checked against the examples.

   Revenue (same as Analysis 1): price + freight_value of each order item,
   counted only for orders with order_status = 'delivered'.
   ===================================================================== */


/* ---------------------------------------------------------------------
   Problem 2.1 · Top Categories by Revenue                      (Medium)
   ---------------------------------------------------------------------
   Write a solution to find the 10 product categories with the highest
   total revenue. For each category, return:
     - category    : the category's English name
     - order_count : the number of distinct orders that contain at least
                     one item of that category
     - revenue     : total revenue, rounded to 2 decimal places

   Return the result table ordered by revenue in descending order.

   Example:
   Order o1 (delivered) has 2 items of health_beauty: 100 + 10 freight each.
   Order o2 (delivered) has 1 item of sports_leisure: 50 + 5 freight.
   Order o3 (canceled)  has 1 item of sports_leisure: 500 + 20 freight.

   Output:
   +----------------+-------------+---------+
   | category       | order_count | revenue |
   +----------------+-------------+---------+
   | health_beauty  | 1           | 220.00  |
   | sports_leisure | 1           | 55.00   |
   +----------------+-------------+---------+
   Explanation: o1 has two items but is ONE order. o3 is canceled,
   so its 520 is not revenue.
   --------------------------------------------------------------------- */

SELECT ct.product_category_name_english AS category,
       COUNT(DISTINCT o.order_id) AS order_count,
       ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
FROM category_translation ct
JOIN products p      ON ct.product_category_name = p.product_category_name
JOIN order_items oi  ON p.product_id = oi.product_id
JOIN orders o        ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY category
ORDER BY revenue DESC
LIMIT 10;
-- Note: JOIN repeats an order once per item, so order_count needs COUNT(DISTINCT).


/* ---------------------------------------------------------------------
   Problem 2.2 · Category Share of Total Revenue                (Medium)
   ---------------------------------------------------------------------
   Write a solution to report, for the 10 categories with the highest
   revenue:
     - category
     - revenue           : rounded to 2 decimal places
     - revenue_share_pct : the category's share of the TOTAL revenue of
                           all categories, as a percentage rounded to
                           2 decimal places

   Return the result table ordered by revenue in descending order.

   Example:
   Category revenues: health_beauty 600, sports_leisure 300, toys 100.
   Output (top 2 shown):
   +----------------+---------+-------------------+
   | category       | revenue | revenue_share_pct |
   +----------------+---------+-------------------+
   | health_beauty  | 600.00  | 60.00             |
   | sports_leisure | 300.00  | 30.00             |
   +----------------+---------+-------------------+
   Explanation: total = 1000, so 600 / 1000 * 100 = 60.00.
   The share is computed against ALL categories, not only the top 10.
   --------------------------------------------------------------------- */

WITH tot_rev AS (
    SELECT SUM(oi.price + oi.freight_value) AS total_revenue
    FROM category_translation ct
    JOIN products p      ON ct.product_category_name = p.product_category_name
    JOIN order_items oi  ON p.product_id = oi.product_id
    JOIN orders o        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
),
cat_rev AS (
    SELECT ct.product_category_name_english AS category,
           SUM(oi.price + oi.freight_value) AS revenue
    FROM category_translation ct
    JOIN products p      ON ct.product_category_name = p.product_category_name
    JOIN order_items oi  ON p.product_id = oi.product_id
    JOIN orders o        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY category
)
SELECT category,
       ROUND(revenue, 2) AS revenue,
       ROUND(100.0 * revenue / total_revenue, 2) AS revenue_share_pct
FROM cat_rev
CROSS JOIN tot_rev
ORDER BY revenue DESC
LIMIT 10;
-- Note: the denominator must come from the same set as the numerator (categorized products).
-- Shorter alternative: drop tot_rev and use SUM(revenue) OVER () in the last SELECT.


/* ---------------------------------------------------------------------
   Problem 2.3 · Top 3 Categories per Year                      (Medium)
   ---------------------------------------------------------------------
   Write a solution to find, for each of the years 2017 and 2018, the
   3 categories with the highest revenue. The year is the year of the
   order's purchase date. If two categories tie, they get the same rank.

   Return order_year, category, revenue (rounded to 2 decimal places)
   and revenue_rank, ordered by order_year, then revenue_rank.

   Example output (numbers are made up):
   +------------+----------------+-----------+--------------+
   | order_year | category       | revenue   | revenue_rank |
   +------------+----------------+-----------+--------------+
   | 2017       | bed_bath_table | 512000.10 | 1            |
   | 2017       | ...            | ...       | 2            |
   | 2017       | ...            | ...       | 3            |
   | 2018       | ...            | ...       | 1            |
   | ...        | ...            | ...       | ...          |
   +------------+----------------+-----------+--------------+
   --------------------------------------------------------------------- */

WITH yearly AS (
    SELECT EXTRACT(YEAR FROM o.order_purchase_timestamp) AS order_year,
           ct.product_category_name_english AS category,
           SUM(oi.price + oi.freight_value) AS revenue
    FROM orders o
    JOIN order_items oi          ON o.order_id = oi.order_id
    JOIN products p              ON oi.product_id = p.product_id
    JOIN category_translation ct ON p.product_category_name = ct.product_category_name
    WHERE o.order_status = 'delivered'
      AND EXTRACT(YEAR FROM o.order_purchase_timestamp) IN (2017, 2018)
    GROUP BY order_year, category
),
ranked AS (
    SELECT order_year, category, revenue,
           RANK() OVER (PARTITION BY order_year ORDER BY revenue DESC) AS revenue_rank
    FROM yearly
)
SELECT order_year, category, ROUND(revenue, 2) AS revenue, revenue_rank
FROM ranked
WHERE revenue_rank <= 3
ORDER BY order_year, revenue_rank;
-- Result: 2017 bed_bath_table 580,949.20 · health_beauty 540,949.44 · watches_gifts 511,800.97
--         2018 health_beauty 866,810.34 · watches_gifts 749,738.44 · bed_bath_table 643,653.48


/* ---------------------------------------------------------------------
   Problem 2.4 · Revenue from Uncategorized Products            (Medium)
   ---------------------------------------------------------------------
   Some products have no category, and some categories have no English
   translation.

   Write a solution that reports the revenue of EVERY category,
   including products without an English category name. Show those
   products under the category name 'unknown'.

   Return category and revenue (rounded to 2 decimal places), ordered
   by revenue in descending order.

   Example:
   Product p1: category beleza_saude → English: health_beauty
   Product p2: category NULL
   Product p3: category pc_gamer → no English translation

   Output:
   +---------------+---------+
   | category      | revenue |
   +---------------+---------+
   | health_beauty | 220.00  |
   | unknown       | 130.00  |
   +---------------+---------+
   Explanation: p2 and p3 have no English category, so their revenue
   goes to 'unknown'.
   Follow-up: what percentage of total revenue is 'unknown'? Was 2.1
   missing anything because of it?
   --------------------------------------------------------------------- */

SELECT COALESCE(ct.product_category_name_english, 'unknown') AS category,
       ROUND(SUM(oi.price + oi.freight_value), 2) AS revenue
FROM orders o
JOIN order_items oi               ON o.order_id = oi.order_id
JOIN products p                   ON oi.product_id = p.product_id
LEFT JOIN category_translation ct ON p.product_category_name = ct.product_category_name
WHERE o.order_status = 'delivered'
GROUP BY category
ORDER BY revenue DESC;

-- 2.4 follow-up: share of 'unknown' (calculate first, filter last)
WITH cat_rev AS (
    SELECT COALESCE(ct.product_category_name_english, 'unknown') AS category,
           SUM(oi.price + oi.freight_value) AS revenue
    FROM orders o
    JOIN order_items oi               ON o.order_id = oi.order_id
    JOIN products p                   ON oi.product_id = p.product_id
    LEFT JOIN category_translation ct ON p.product_category_name = ct.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY category
),
with_share AS (
    SELECT category, revenue,
           100.0 * revenue / SUM(revenue) OVER () AS revenue_share_pct
    FROM cat_rev
)
SELECT category, ROUND(revenue, 2) AS revenue, ROUND(revenue_share_pct, 2) AS revenue_share_pct
FROM with_share
WHERE category = 'unknown';
-- Result: unknown = 203,353.84 (1.32% of revenue, rank 19 of all categories).
-- Only the products -> category_translation join can lose rows, so only that join is LEFT.


/* =====================================================================
   Findings
   1. Same top 3, new leader: bed_bath_table, health_beauty and
      watches_gifts were the top 3 categories in both 2017 and 2018, but
      health_beauty moved from 2nd to 1st. Its revenue in Jan–Aug 2018
      (866.8K BRL) was 60% higher than in all of 2017 (540.9K BRL), while
      bed_bath_table grew only 11% and fell from 1st to 3rd.
   2. Products without an English category name ('unknown') account for
      203.4K BRL, 1.32% of delivered revenue. That is more than whole
      categories such as electronics, so they should not be dropped
      silently with an INNER JOIN.
   ===================================================================== */
