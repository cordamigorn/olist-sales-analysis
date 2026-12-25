/* =====================================================================
   Analysis 8 · Who Are the Best Sellers? · Olist (PostgreSQL)
   Solutions written by me as SQL practice.

   Definitions:
   * Only orders with order_status = 'delivered'.
   * revenue = price + freight_value.
   * State = the SELLER's state (Analysis 3 used the customer's state).
   ===================================================================== */


/* 8.1 · Seller overview ---------------------------------------------------- */
WITH seller_rev AS (	SELECT 	s.seller_id, 
								s.seller_state, 
								SUM(oi.price + oi.freight_value) AS revenue
						FROM 	sellers s JOIN order_items oi ON s.seller_id = oi.seller_id 
								JOIN orders o ON oi.order_id = o.order_id
						WHERE 	order_status = 'delivered'
						GROUP BY s.seller_id)
SELECT 	COUNT(*) AS active_sellers,
		COUNT(DISTINCT seller_state) AS seller_states,
		ROUND(AVG(revenue), 2) AS avg_revenue_per_seller
FROM seller_rev;

-- Result: 2,970 active sellers · 22 states · 5,191.84 per seller.
-- Check: 2,970 x 5,191.84 = 15.42M = total delivered revenue.


/* 8.2 · Revenue by seller state -------------------------------------------- */
WITH seller_rev AS (SELECT	s.seller_id, s.seller_state, SUM(oi.price + oi.freight_value) AS revenue
					FROM 	sellers s JOIN order_items oi ON s.seller_id = oi.seller_id 
							JOIN orders o ON oi.order_id = o.order_id
					WHERE o.order_status = 'delivered'
					GROUP BY s.seller_id)
SELECT 	seller_state,
		COUNT(*) AS seller_count,
		ROUND(SUM(revenue), 2) AS revenue,
		ROUND(SUM(revenue) * 100.0 / SUM(SUM(revenue)) OVER (), 2) AS pct_of_revenue
FROM seller_rev
GROUP BY seller_state
ORDER BY revenue DESC;

-- Result (top 5): SP 1,769 sellers 9.96M 64.57% · PR 335 1.42M 9.24% ·
-- MG 236 1.18M 7.68% · RJ 163 0.91M 5.91% · SC 184 0.72M 4.65%.
-- SP sellers make 65% of revenue, SP customers only about 37%
-- (Analysis 3): most products travel from SP to other states.


/* 8.3 · Top 3 sellers in each state (states with 10+ sellers) --------------- */
WITH seller_rev AS (SELECT	s.seller_id,
							s.seller_state,
							SUM(oi.price + oi.freight_value) AS revenue,
							COUNT(DISTINCT o.order_id) AS order_count
					FROM 	sellers s JOIN order_items oi ON s.seller_id = oi.seller_id 
							JOIN orders o ON oi.order_id = o.order_id
					WHERE order_status = 'delivered'
					GROUP BY s.seller_id),
ranked AS (	SELECT 	seller_state,
					seller_id,
					order_count,
					revenue,
					RANK() OVER (PARTITION BY seller_state ORDER BY revenue DESC) AS state_rank,
					COUNT(*) OVER (PARTITION BY seller_state) AS state_sellers
			FROM seller_rev)
SELECT	seller_state,
		state_rank,
		seller_id,
		order_count,
		ROUND(revenue, 2) AS revenue
FROM	ranked
WHERE	state_rank <= 3 AND state_sellers >= 10
ORDER BY seller_state, state_rank;

-- Result: 33 rows = 11 states x 3. In BA the top seller earned 230,797,
-- about 12x the second one (18,733).


/* 8.4 · How concentrated is seller revenue? ---------------------------------- */
WITH seller_rev AS 	(SELECT 	s.seller_id, 
							SUM(oi.price + oi.freight_value) AS revenue
					FROM 	sellers s JOIN order_items oi ON s.seller_id = oi.seller_id
							JOIN orders o ON oi.order_id = o.order_id
					WHERE 	order_status = 'delivered'
					GROUP BY s.seller_id),
ranked AS 	(SELECT COUNT(*) OVER () AS total_sellers,
					ROW_NUMBER() OVER (ORDER BY revenue DESC) AS rn,
					revenue
			FROM seller_rev)
SELECT	COUNT(*) AS total_sellers,
		COUNT(*) FILTER (WHERE rn <= total_sellers * 0.1) AS top_10pct_sellers,
		ROUND(SUM(revenue) FILTER (WHERE rn <= total_sellers * 0.1) * 100.0 / SUM(revenue), 2) AS top_10pct_revenue_share
FROM 	ranked;

-- Result: the top 297 of 2,970 sellers bring 66.29% of revenue.
