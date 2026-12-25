# E-commerce Advanced Analytics — SQL Server

Analyze revenue, customer retention, product performance, and repeat purchasing from a small synthetic retail dataset.

## Skills
CTEs, window functions (LAG, LEAD, SUM OVER), cohort retention, RFM scoring with NTILE, conditional aggregation, ranking, and reusable views.

## Business questions
1. How are monthly revenue, orders, AOV, and growth trending?
2. How many customers from each first-purchase cohort return in later months?
3. Which customers are champions, loyal, at risk, or potential growth?
4. Which products lead their category and what share of category revenue do they generate?
5. How frequently do customers repurchase, and how does cumulative revenue grow?

## Run
Execute `01_ecommerce_analytics.sql` in a dedicated SQL Server sandbox using SSMS.

## Definitions
Only Completed orders contribute to recognized revenue. Net line revenue = quantity × unit price − discount. Cohort month is the month of the first completed order. All records are fictional.
