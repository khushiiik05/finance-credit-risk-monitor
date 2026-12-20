-- 05_kpis.sql
-- KPI views for the monthly risk pack. Power BI recomputes these with DAX;
-- the views document the definitions and let them be checked in SQL.

-- Portfolio trend: one row per month.
DROP VIEW IF EXISTS v_kpi_portfolio_monthly;
CREATE VIEW v_kpi_portfolio_monthly AS
SELECT
    month_start,
    COUNT(*)                                   AS customers,
    SUM(is_delinquent)                         AS delinquent_customers,
    ROUND(AVG(is_delinquent), 4)               AS delinquency_rate,
    ROUND(AVG(delinquency_bucket = '3+ months late'), 4) AS severe_delinquency_rate,
    SUM(bill_amt)                              AS total_balance,
    ROUND(AVG(utilization), 4)                 AS avg_utilization
FROM v_monthly_status
GROUP BY month_start;

-- Segment view: latest-month delinquency and next-month default by segment.
DROP VIEW IF EXISTS v_kpi_segments;
CREATE VIEW v_kpi_segments AS
WITH latest AS (
    SELECT c.*, CASE WHEN c.pay_0 >= 1 THEN 1 ELSE 0 END AS delinquent_sep
    FROM stg_clients AS c
),
by_segment AS (
    SELECT 'Age band' AS segment_type, age_band AS segment, delinquent_sep, default_next_month FROM latest
    UNION ALL
    SELECT 'Education', education, delinquent_sep, default_next_month FROM latest
    UNION ALL
    SELECT 'Credit limit (NT$)', limit_band, delinquent_sep, default_next_month FROM latest
)
SELECT
    segment_type,
    segment,
    COUNT(*)                              AS customers,
    ROUND(AVG(delinquent_sep), 4)         AS delinquency_rate_sep,
    ROUND(AVG(default_next_month), 4)     AS default_rate_next_month
FROM by_segment
GROUP BY segment_type, segment;
