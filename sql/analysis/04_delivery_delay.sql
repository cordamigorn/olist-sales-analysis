/* =====================================================================
   Analysis 4 · Late Deliveries · Olist (PostgreSQL)
   Solutions written by me as SQL practice.

   Definitions:
   * Only orders with order_status = 'delivered'.
   * LATE = delivered to the customer on a later DATE than the estimated
     delivery date (dates compared, not timestamps, because the estimate
     is stored at 00:00).
   * delivery_days = order_delivered_customer_date::date
                     - order_purchase_timestamp::date
   * Location = the customer's state.
   ===================================================================== */


/* 4.0 · Data quality check ---------------------------------------------
   Delivered orders with no delivery date. */
SELECT COUNT(*) AS missing_delivery_date
FROM orders
WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL;

-- Result: 8 orders. We can't tell whether they were late, so they are
-- excluded from every query below (and the exclusion is reported).


/* 4.1 · Overall late delivery rate -------------------------------------
   One filter, two counts from the same rows: COUNT(*) FILTER (...). */
WITH wout_per AS (	SELECT 	COUNT(*) AS total_orders, 
							COUNT(*) FILTER (WHERE order_delivered_customer_date::date  >  order_estimated_delivery_date::date) AS late_orders
					FROM 	orders
					WHERE 	order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL)
SELECT total_orders, late_orders, ROUND(late_orders * 100.0 / total_orders, 2) AS late_pct
FROM wout_per;

-- Result: 96,470 delivered orders, about 6.8% late.


/* 4.2 · Late rate by state ----------------------------------------------
   States with fewer than 500 delivered orders are dropped: small groups
   give misleading percentages. The filter is in HAVING because the
   count per state only exists after GROUP BY. */
WITH wout_per AS (	SELECT 	c.customer_state AS state, 
							COUNT(*) AS total_orders,
							COUNT(*) FILTER (WHERE order_delivered_customer_date::date  >  order_estimated_delivery_date::date) AS late_orders
					FROM 	customers c JOIN orders o ON c.customer_id = o.customer_id
					WHERE 	order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
					GROUP BY c.customer_state
					HAVING 	COUNT(*) >= 500)
SELECT state, total_orders, late_orders, ROUND(late_orders * 100.0 / total_orders, 2) AS late_pct
FROM wout_per
ORDER BY late_pct DESC;


/* 4.3 · Delivery time and days late by state ----------------------------
   avg_days_late averages ONLY the late orders (AVG ... FILTER). Without
   the filter the average is negative, because most orders arrive early. */
WITH wout_filter AS (SELECT	c.customer_state AS state, 
							ROUND(AVG(order_delivered_customer_date::date - order_purchase_timestamp::date), 1) AS avg_delivery_days, 
							ROUND(AVG(order_delivered_customer_date::date  -  order_estimated_delivery_date::date) FILTER (WHERE order_delivered_customer_date::date  >  order_estimated_delivery_date::date), 1) AS avg_days_late
					FROM	customers c JOIN orders o ON c.customer_id = o.customer_id
					WHERE	o.order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
					GROUP BY c.customer_state
					HAVING COUNT(*) >= 500)
SELECT state, avg_delivery_days, avg_days_late
FROM wout_filter
ORDER BY avg_delivery_days DESC;

-- Result: 17 states pass the filter. Slowest: PA 23.7 days, MA 21.5,
-- CE 21.2 (late CE orders are 15.2 days late on average). The 6
-- slowest are all North/Northeast states, far from São Paulo (7th is MT).


/* 4.4 · Delivery buckets (CASE WHEN) ------------------------------------
   Label each order in a CTE, then group the labels outside.
   SUM(COUNT(*)) OVER () = total of all groups. */
WITH wout_perc AS (SELECT	CASE
								WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date) < 0 THEN 'early'
								WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date) = 0 THEN 'on time'
								WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date) BETWEEN 1 AND 7 THEN '1-7 days late'
								ELSE '8+ days late'
							END AS delivery_status
					FROM 	orders
					WHERE 	order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL)
SELECT 	delivery_status, 
		COUNT(*) AS order_count, 
		ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM	wout_perc
GROUP BY delivery_status
ORDER BY order_count DESC;

-- Result: early 88,644 (91.89%) · 1-7 days late 3,672 (3.81%) ·
-- 8+ days late 2,862 (2.97%) · on time 1,292 (1.34%).
-- Check: rows sum to 96,470 (same as 4.1) and late buckets give the same
-- late rate as 4.1, so the two queries agree.
