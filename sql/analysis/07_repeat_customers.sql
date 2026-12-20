/* =====================================================================
   Analysis 7 · Do Customers Come Back? · Olist (PostgreSQL)
   Solutions written by me as SQL practice.

   Definitions:
   * Only orders with order_status = 'delivered'.
   * Olist gives every ORDER a new customer_id. The real person is
     customer_unique_id, so "customer" always means customer_unique_id.
   * Repeat customer = 2+ delivered orders.
   ===================================================================== */


/* 7.0 · customer_id vs customer_unique_id --------------------------------- */
SELECT COUNT(DISTINCT customer_id) AS customer_ids,
       COUNT(DISTINCT customer_unique_id) AS unique_customers
FROM customers;

-- Result: 99,441 customer_ids but 96,096 real customers. Counting by
-- customer_id would make every customer look like a one-time buyer.


/* 7.1 · Repeat customer rate ---------------------------------------------- */
WITH cust AS (	SELECT 	c.customer_unique_id, 
						COUNT(*) AS order_count
				FROM 	customers c JOIN orders o ON c.customer_id = o.customer_id
				WHERE order_status = 'delivered'
				GROUP BY c.customer_unique_id)
SELECT 	COUNT(*) AS total_customers, 
		COUNT(*) FILTER (WHERE order_count > 1) AS repeat_customers, 
		ROUND(COUNT(*) FILTER (WHERE order_count > 1) * 100.0 / COUNT(*), 2) AS repeat_pct
FROM cust;

-- Result: 93,358 customers · 2,801 repeat · 3.00%


/* 7.2 · Orders per customer ------------------------------------------------ */
WITH cust AS (	SELECT 	c.customer_unique_id,
						COUNT(*) AS order_count
				FROM customers c JOIN orders o ON c.customer_id = o.customer_id
				WHERE order_status = 'delivered'
				GROUP BY c.customer_unique_id),
grouped AS (	SELECT
					CASE
						WHEN order_count = 1 THEN '1 order'
						WHEN order_count = 2 THEN '2 order'
						WHEN order_count >= 3 THEN '3+ order'
					END AS order_group
				FROM cust)
SELECT 	order_group, 
		COUNT(*) AS customer_count,
		ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_customers
FROM grouped
GROUP BY order_group
ORDER BY CASE order_group
             WHEN '1 order'  THEN 1
             WHEN '2 order'  THEN 2
             ELSE 3
         END;

-- Result: 1 order 90,557 (97.00%) · 2 orders 2,573 (2.76%) ·
-- 3+ orders 228 (0.24%). Check: 2,573 + 228 = 2,801 = 7.1.


/* 7.3 · Are repeat customers worth more? -----------------------------------
   Revenue is summed per order first, then per customer (no fan-out). */
WITH order_rev AS (	SELECT order_id, SUM(price + freight_value) AS rev
					FROM order_items
					GROUP BY order_id),
cust AS (	SELECT c.customer_unique_id, COUNT(*) AS orders, SUM(rev) AS revenue
			FROM customers c JOIN orders o ON c.customer_id = o.customer_id
					JOIN order_rev orev ON o.order_id = orev.order_id
			WHERE order_status = 'delivered'
			GROUP BY customer_unique_id)
SELECT
	CASE
		WHEN orders >= 2 THEN 'repeat'
		ELSE 'one-time'
	END AS customer_type,
	COUNT(*) AS customer_count,
	ROUND(AVG(revenue), 2) AS avg_revenue_per_customer,
	ROUND(SUM(revenue) / SUM(orders), 2) AS avg_order_value
FROM cust
GROUP BY customer_type;

-- Result: repeat   2,801 · 308.53 per customer · 145.95 per order
--         one-time 90,557 · 160.73 per customer · 160.73 per order
-- Repeat customers spend ~1.9x in total but slightly less per order:
-- their value comes from frequency, not basket size.


/* 7.4 · Time to second purchase --------------------------------------------
   LEAD puts the next order's date on each row; rn = 1 with a non-null
   next date keeps exactly one row per repeat customer. */
WITH ordered AS (	SELECT 	c.customer_unique_id, 
							o.order_purchase_timestamp AS purchase_date, 
							ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp) AS rn,
							LEAD(o.order_purchase_timestamp) OVER (PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp) AS next_date
					FROM customers c JOIN orders o ON c.customer_id = o.customer_id
					WHERE order_status = 'delivered'),
gaps AS (	SELECT next_date::date - purchase_date::date AS days
			FROM ordered
			WHERE rn = 1 AND next_date IS NOT NULL)
SELECT 	COUNT(*) AS repeat_customers,
		ROUND(AVG(days), 1) AS avg_days_to_second,
		ROUND(COUNT(*) FILTER (WHERE days <= 30) * 100.0 / COUNT(*), 2) AS pct_within_30_days
FROM gaps;

-- Result: 2,801 repeat customers (same as 7.1) · average 81.2 days ·
-- 50.55% within 30 days. The average is pulled up by a few late
-- returners (a median would describe this better). Same-day second
-- orders are likely one shopping session split into two orders.
