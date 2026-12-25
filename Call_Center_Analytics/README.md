# Call Center Analytics — SQL Server

A contact-center performance project built around queue, agent, and interaction data.

## Skills
T-SQL joins, conditional aggregation, CTEs, window functions (LAG, DENSE_RANK, rolling windows), views, date logic, NULLIF-safe ratios, and KPI definition.

## KPIs
- Offered, answered, and abandoned interactions
- Answer and abandon rates
- Service level (answered within queue threshold / answered)
- Average handling time (talk + hold + after-call work)
- Agent quality and productivity ranking
- Day-over-day and rolling service-level trends

## Run
Execute `01_call_center_analytics.sql` in a SQL Server sandbox using SSMS. The script creates reproducible synthetic tables and sample data.

## Important assumptions
SLA uses answered interactions as its denominator. AHT includes talk, hold, and after-call work. Sample data is illustrative, not a performance benchmark.
