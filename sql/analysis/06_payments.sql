/* =====================================================================
   Analysis 6 · How Do Customers Pay? · Olist (PostgreSQL)
   Solutions written by me as SQL practice.

   Definitions:
   * Only orders with order_status = 'delivered'.
   * One order can have several payment rows (e.g. voucher + card).
   ===================================================================== */


/* 6.0a · Delivered orders with more than one payment row ------------------ */
SELECT COUNT(DISTINCT op.order_id) AS orders_with_multiple_payments
FROM order_payments op JOIN orders o ON op.order_id = o.order_id
WHERE payment_sequential >= 2 AND order_status = 'delivered';


/* 6.0b · Payment rows by type -----------------------------------------------
   'not_defined' exists in the payments table but not among delivered
   orders. */
SELECT payment_type, COUNT(*) AS payment_rows
FROM order_payments op JOIN orders o ON op.order_id = o.order_id
WHERE order_status = 'delivered'
GROUP BY payment_type
ORDER BY payment_rows DESC;


/* 6.1 · Payment method share ------------------------------------------------ */
WITH wout_perc AS (	SELECT 	op.payment_type AS payment_type, 
							COUNT(DISTINCT op.order_id) AS order_count, 
							SUM(payment_value) AS total_value
					FROM 	order_payments op JOIN orders o ON op.order_id = o.order_id
					WHERE 	order_status = 'delivered'
					GROUP BY op.payment_type)
SELECT 	payment_type, 
		order_count, 
		ROUND(total_value, 2) AS total_value,
		ROUND(100.0 * total_value / SUM(total_value) OVER (), 2) AS pct_of_value
FROM 	wout_perc
ORDER BY total_value DESC;

-- Result: credit_card 74,304 orders · 12.10M · 78.46%
--         boleto      19,191 orders · 2.77M  · 17.96%
--         voucher      3,679 orders · 0.34M  ·  2.22%
--         debit_card   1,485 orders · 0.21M  ·  1.35%
-- order_count sums to 98,659, more than the number of orders, because an
-- order paid with two methods is counted under both.


/* 6.2 · Credit card installments ------------------------------------------
   Values that fit no bucket go to 'invalid' instead of ELSE '11+', so bad
   data is visible instead of hidden in the last bucket. */
WITH install_split AS (	SELECT
								op.order_id,
								payment_value,
							CASE
								WHEN (payment_installments = 1) THEN '1 (no split)'
								WHEN (payment_installments BETWEEN 2 AND 3) THEN '2-3'
								WHEN (payment_installments BETWEEN 4 AND 6) THEN '4-6'
								WHEN (payment_installments BETWEEN 7 AND 10) THEN '7-10'
								WHEN (payment_installments >= 11) THEN '11+'
								ELSE 'invalid'
							END installments_split
						FROM order_payments op JOIN orders o ON op.order_id = o.order_id
						WHERE order_status = 'delivered' AND payment_type = 'credit_card')
SELECT 	installments_split, 
		COUNT(*) AS payment_rows, 
		ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_rows,
		ROUND(AVG(payment_value), 2) AS avg_payment_value
FROM 	install_split
GROUP BY installments_split
ORDER BY CASE installments_split
             WHEN '1 (no split)' THEN 1
             WHEN '2-3'          THEN 2
             WHEN '4-6'          THEN 3
             WHEN '7-10'         THEN 4
             WHEN '11+'          THEN 5
             ELSE 6
         END;

-- Result: 1 (no split) 33.20% · avg  95.60
--         2-3          29.82% · avg 133.63
--         4-6          21.17% · avg 180.48
--         7-10         15.37% · avg 330.87
--         11+           0.44% · avg 359.40
--         invalid       2 rows (installments below 1)


/* 6.3 · Reconciliation: do payments match sales? ----------------------------
   Each table is aggregated per order BEFORE the join. Joining the raw
   tables would multiply rows (2 payments x 3 items = 6 rows) and inflate
   both totals. Tolerance: 1.00 BRL. */
WITH paid AS (	SELECT order_id, SUM(payment_value) AS paid
				FROM order_payments
				GROUP BY order_id),
sold AS (	SELECT order_id, SUM(price + freight_value) AS sold
			FROM order_items 
			GROUP BY order_id),
wout_pct AS (SELECT COUNT(*) AS orders_checked, 
					COUNT(*) FILTER (WHERE ABS(p.paid - s.sold) <= 1) AS orders_matching, 
					COUNT(*) FILTER (WHERE ABS(p.paid - s.sold) > 1) AS orders_mismatching
			FROM 	orders o JOIN paid p ON o.order_id = p.order_id
        			JOIN sold s ON o.order_id = s.order_id
			WHERE 	order_status = 'delivered')
SELECT	orders_checked, 
		orders_matching, 
		orders_mismatching, 
		ROUND(orders_matching * 100.0 / orders_checked, 2) AS pct_matching
FROM 	wout_pct;

-- Result: 96,477 checked · 96,231 matching · 246 mismatching · 99.75%.
-- 96,477 is one less than the 96,478 delivered orders: one delivered
-- order has no payment row (or no item row) and drops out of the join.
-- Next step for the 246: look at the size of the gaps, then send the list
-- to the owners of the payment data.
