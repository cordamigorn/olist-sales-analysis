# Olist E-Commerce Sales Analysis (SQL + Power BI)

An end-to-end analysis of **~100,000 real orders** from Olist, a Brazilian e-commerce marketplace (2016–2018). The data is loaded into **PostgreSQL**, analysed with **SQL** (JOINs, CTEs, window functions) and visualised in a **Power BI** dashboard.

**Dataset:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle, CC BY-NC-SA 4.0). 9 related tables: orders, items, payments, reviews, customers, sellers, products, geolocation and category translations.

## Dashboard

**Page 1 · Sales Overview**

![Sales Overview dashboard: KPI cards, monthly revenue, top categories, top states, payment methods](dashboard/sales_overview.png)

**Page 2 · Delivery & Satisfaction**

![Delivery and Satisfaction dashboard: orders and average review by delivery status, late delivery rate by state](dashboard/delivery_satisfaction.png)

Built in Power BI on a star-schema style model, with DAX measures for revenue, orders, average order value and late delivery rate. A date slicer filters the Sales Overview page. The dashboard figures were checked against the SQL results. [Download the .pbix file](dashboard/olist_dashboard.pbix) to explore it in Power BI Desktop.

## Highlights

- **Late deliveries cost about 2 stars:** late orders average 2.27 stars, all others 4.29.
- **Distance alone doesn't explain the delays:** Rio de Janeiro is close to São Paulo, where most sellers are, and still about 12% late against a 6.8% average.
- **97% of customers buy only once,** and repeat customers spend about twice as much in total.
- **The top 10% of sellers bring 66% of revenue,** a real dependency risk for the marketplace.
- **Revenue grew 143%** between Jan–Aug 2017 and Jan–Aug 2018, with a Black Friday peak in November 2017.

## Business questions

| # | Question | SQL techniques |
|---|---|---|
| 1 | How did revenue and order volume change month by month? | `DATE_TRUNC`, `LAG` |
| 2 | Which product categories generate the most revenue? | multi-table `JOIN`, `GROUP BY` |
| 3 | Which states and cities bring the most revenue? | `JOIN`, `RANK` |
| 4 | How often are orders delivered late, and where? | date arithmetic, `CASE` |
| 5 | Do late deliveries lead to lower review scores? | `CTE`, conditional aggregation |
| 6 | Which payment methods and installment plans do customers use? | `GROUP BY`, percentages |
| 7 | How many customers come back for a second purchase? | `COUNT(DISTINCT)`, `CTE` |
| 8 | Who are the top sellers in each state? | `RANK() OVER (PARTITION BY ...)` |

## All insights

**Revenue definition:** item price + freight from delivered orders (`order_items`). Used consistently in every analysis.

1. **Black Friday peak:** revenue peaked in November 2017, **+53.6% vs October**, then fell back in December. ([analysis 1](sql/analysis/01_monthly_revenue.sql))
2. **Incomplete edge months:** Sep–Dec 2016 have only 1–265 delivered orders and November 2016 is missing, so trend comparisons start in January 2017.
3. **Year-over-year growth:** January–August revenue grew from **3.47M to 8.45M BRL (+143%, about 2.4x)** between 2017 and 2018. Same months are compared because 2018 data ends in August. ([analysis 1](sql/analysis/01_monthly_revenue.sql))
4. **Same top 3, new leader:** bed_bath_table, health_beauty and watches_gifts were the top 3 categories in both 2017 and 2018, but **health_beauty moved from 2nd to 1st**: its Jan–Aug 2018 revenue (866.8K BRL) was **60% higher than all of 2017**. ([analysis 2](sql/analysis/02_category_revenue.sql))
5. **Uncategorized products matter:** products without an English category name bring **203.4K BRL (1.32% of revenue)**, more than whole categories such as electronics, so the analysis keeps them with a LEFT JOIN instead of dropping them. ([analysis 2](sql/analysis/02_category_revenue.sql))
6. **Two states carry the business:** São Paulo (5.77M BRL) and Rio de Janeiro (2.06M BRL) together bring **more than half of delivered revenue**; São Paulo state alone has 40,501 delivered orders, over 3x any other state. ([analysis 3](sql/analysis/03_state_city_revenue.sql))
7. **Revenue concentrates in capitals:** São Paulo city (2.11M BRL) earns about **2x Rio de Janeiro city** and about **10x Campinas**, the second city of its own state, so a pickup point in each state capital would cover most demand. ([analysis 3](sql/analysis/03_state_city_revenue.sql))
8. **Estimates are very conservative:** **91.9% of delivered orders arrive before the estimated date** and only 1.3% on the exact day. About 6.8% are late, and almost half of those (3.0% of all orders) are **8+ days late**. ([analysis 4](sql/analysis/04_delivery_delay.sql))
9. **Slow and late are not the same map:** the 6 slowest states are all in the North/Northeast (Pará averages **23.7 days**), and Maranhão, Ceará and Bahia have some of the highest late rates. But **Rio de Janeiro, close to São Paulo, is also about 12% late**, almost twice the 6.8% average and with over 12,000 orders, so distance alone doesn't explain the delays. ([analysis 4](sql/analysis/04_delivery_delay.sql))
10. **Lateness costs about 2 stars:** late orders average **2.27 stars vs 4.29** for orders that are not late. The damage grows with the delay: **49% of orders 1–7 days late and 79% of orders 8+ days late get a 1–2 star review**, against 9% of early orders. ([analysis 5](sql/analysis/05_delivery_vs_reviews.sql))
11. **It's the delay, not the region:** in every state with the largest gaps, including northern states such as Pará and Ceará, on-time orders still score about **4.2–4.4**, while late orders fall to about **2**. Customers in the North don't rate lower by default; they receive more late orders. ([analysis 5](sql/analysis/05_delivery_vs_reviews.sql))
12. **Cards drive the business:** credit cards carry **78.5% of payment value** and boleto 18%. Two thirds of card payments are split into installments, and the average payment grows from **96 BRL with no split to 331 BRL with 7–10 installments**, so installments mainly support expensive orders. ([analysis 6](sql/analysis/06_payments.sql))
13. **Payments reconcile with sales:** for **99.75% of delivered orders**, the amount paid matches item price + freight within 1 BRL. The 246 mismatches, one order missing from the join, and 2 card payments with fewer than 1 installment are flagged for follow-up. ([analysis 6](sql/analysis/06_payments.sql))
14. **97% of customers buy only once:** out of 93,358 customers (by `customer_unique_id`; `customer_id` is new for every order), only **2,801 (3.0%) placed a second delivered order** and 228 a third. ([analysis 7](sql/analysis/07_repeat_customers.sql))
15. **Repeat customers are worth ~2x, through frequency:** they spend **309 BRL vs 161 BRL** in total, but slightly less per order (146 vs 161). Half of them return **within 30 days**, though the average is 81 days because a few return much later. ([analysis 7](sql/analysis/07_repeat_customers.sql))
16. **Products ship from São Paulo:** sellers in SP make **65% of revenue**, but SP customers account for only about 37%, so most products travel to other states. This helps explain the long delivery times in the North. ([analysis 8](sql/analysis/08_top_sellers.sql))
17. **A few sellers carry the marketplace:** the top 10% (297 of 2,970) bring **66% of revenue**. In Bahia the top seller earns about 12x the second one. ([analysis 8](sql/analysis/08_top_sellers.sql))

## Data model

![ER diagram](docs/erd.png)

9 tables, ~1.55M rows. `orders` and `order_items` are the core transaction tables; `customers`, `products` and `sellers` describe who bought, what and from whom. `category_translation` and `geolocation` are lookups joined on category name and zip code (no foreign key).

## Repository structure

```
sql/
  01_create_tables.sql          # table definitions (primary keys, data types)
  02_load_data.psql             # loads the 9 CSV files with \copy
  03_constraints_and_checks.sql # foreign keys, indexes, row-count validation
  analysis/                     # one file per business question
    01_monthly_revenue.sql
    02_category_revenue.sql
    03_state_city_revenue.sql
    04_delivery_delay.sql
    05_delivery_vs_reviews.sql
    06_payments.sql
    07_repeat_customers.sql
    08_top_sellers.sql
dashboard/                      # Power BI file (.pbix) and screenshots
docs/erd.png                    # ER diagram
practice/                       # SQL warm-up exercises
```

## How to reproduce

1. Download the dataset from Kaggle and extract it to `C:/olist`.
2. Create a PostgreSQL database called `olist`.
3. Run `sql/01_create_tables.sql` in pgAdmin's Query Tool.
4. Open pgAdmin's **PSQL Tool** on the `olist` database and paste `sql/02_load_data.psql`.
5. Run `sql/03_constraints_and_checks.sql`: every table should show `OK`.

## Tools

PostgreSQL 17 · pgAdmin 4 · Power BI Desktop
