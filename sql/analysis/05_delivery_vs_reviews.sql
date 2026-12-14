/* =====================================================================
   Analysis 5 · Do Late Deliveries Hurt Review Scores? · Olist (PostgreSQL)
   Solutions written by me as SQL practice.

   Definitions:
   * Order set = same as Analysis 4.1: order_status = 'delivered' and a
     delivery date exists.
   * LATE = order_delivered_customer_date::date
            > order_estimated_delivery_date::date
   * Each order counts once. Some orders have more than one review, so
     scores are first averaged per order (CTE "scored") and only then
     joined to orders. Joining reviews directly would duplicate those
     orders and give them double weight in the averages.
   * Orders without a review are left out (inner JOIN).
   ===================================================================== */


/* 5.0a · Orders with more than one review -------------------------------- */
SELECT COUNT(*) AS orders_with_multiple_reviews
FROM (	SELECT order_id, COUNT(*) AS review_count
		FROM order_reviews
		GROUP BY order_id
		HAVING COUNT(*) > 1) AS multi;

-- Result: 547 orders have more than one review, which is why scores are
-- averaged per order before joining.


/* 5.0b · Orders in the set with no review ------------------------------- */
SELECT COUNT(*) AS orders_without_review
FROM order_reviews orev RIGHT JOIN orders o ON orev.order_id = o.order_id
WHERE orev.order_id IS NULL AND order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL;

-- Result: 646 delivered orders have no review and are left out.


/* 5.1 · Late vs not late ------------------------------------------------- */
WITH scored AS (	SELECT order_id, AVG(review_score) AS score
					FROM order_reviews
					GROUP BY order_id),
labeled AS (	SELECT
					order_id,
					CASE
						WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date > 0) THEN 'late'
						ELSE 'not late'
					END AS delivery_group
				FROM orders
				WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL)
SELECT delivery_group, COUNT(*) AS order_count, ROUND(AVG(score), 2) AS avg_score
FROM labeled l JOIN scored s ON l.order_id = s.order_id 
GROUP BY delivery_group
ORDER BY avg_score DESC;

-- Result: not late 89,443 orders, avg 4.29 · late 6,381 orders, avg 2.27.
-- Check: 89,443 + 6,381 = 95,824 = 96,470 (Analysis 4.1) - 646 (5.0b).


/* 5.2 · Score by delivery bucket ------------------------------------------
   pct_low_score = share of orders with a score of 1–2.
   ORDER BY CASE gives a custom order (best to worst delivery). */
WITH scored AS (	SELECT order_id, AVG(review_score) AS avg_score
					FROM order_reviews
					GROUP BY order_id),
labeled AS (	SELECT
					order_id,
					CASE
						WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date < 0) THEN 'early'
						WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date = 0) THEN 'on time'
						WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date BETWEEN 1 and 7) THEN '1-7 days late'
						ELSE '8+ days late'
					END AS delivery_status
				FROM orders
				WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL)
SELECT 	delivery_status, 
		COUNT(*) AS order_count, 
		ROUND(AVG(avg_score), 2) AS avg_score, 
		ROUND(COUNT(*) FILTER (WHERE avg_score <= 2) * 100.0 / COUNT(*), 2) AS pct_low_score
FROM scored s JOIN labeled l on s.order_id = l.order_id
GROUP BY delivery_status
ORDER BY CASE delivery_status
             WHEN 'early'   THEN 1
             WHEN 'on time' THEN 2
             WHEN '1-7 days late' THEN 3
             WHEN '8+ days late' THEN 4
         END;

-- Result:
--   early          88,163 orders · avg 4.29 · 9.19% low scores
--   on time         1,280 orders · avg 4.04 · 12.27%
--   1-7 days late   3,600 orders · avg 2.72 · 49.36%
--   8+ days late    2,781 orders · avg 1.70 · 79.18%


/* 5.3 · Is it the delay or the state? -------------------------------------
   Claim to test: "customers in some states just give lower scores".
   Two averages on one row per state (AVG ... FILTER). If the gap between
   late and not-late orders is large in every state, the delay, not the
   state, explains the low scores.
   Note: HAVING counts reviewed orders (after the JOIN). */
WITH scored AS (	SELECT order_id, AVG(review_score) AS avg_score
					FROM order_reviews
					GROUP BY order_id),
labeled AS (	SELECT
					order_id,
					c.customer_state AS state,
					CASE
						WHEN (order_delivered_customer_date::date - order_estimated_delivery_date::date > 0) THEN 'late'
						ELSE 'not late'
					END AS delivery_group
				FROM orders o JOIN customers c ON o.customer_id = c.customer_id
				WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL),
state_scores AS (	SELECT state,
					        ROUND(AVG(avg_score) FILTER (WHERE delivery_group = 'not late'), 2) AS avg_score_not_late,
					        ROUND(AVG(avg_score) FILTER (WHERE delivery_group = 'late'), 2) AS avg_score_late
					FROM labeled l JOIN scored s ON l.order_id = s.order_id 
					GROUP BY state
					HAVING COUNT(*) >= 500)
SELECT  state, avg_score_not_late, avg_score_late,
        avg_score_not_late - avg_score_late AS score_gap
FROM    state_scores
ORDER BY score_gap DESC;

-- Result (largest gaps): RJ 4.24 vs 1.91 (gap 2.33) · DF 4.26 vs 1.97 ·
-- PE 4.30 vs 2.03 · PA 4.15 vs 1.92 · CE 4.24 vs 2.04 · RS · MS (gap 2.07).
-- Not-late orders score about 4.2-4.4 in these states, including northern
-- ones like PA and CE, so the low scores come from the delay, not the state.
