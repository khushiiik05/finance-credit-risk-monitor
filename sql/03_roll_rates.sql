-- 03_roll_rates.sql
-- Month-to-month roll rates: of the customers in a delinquency bucket in one
-- month, what share sit in each bucket the next month?
-- Built from the wide staging view (one scan per month pair) rather than a
-- self-join of v_monthly_status, which SQLite cannot index.

DROP VIEW IF EXISTS v_roll_rates;
CREATE VIEW v_roll_rates AS
WITH buckets AS (
    SELECT
        id,
        CASE WHEN pay_6 <= 0 THEN 1 WHEN pay_6 <= 2 THEN 2 ELSE 3 END AS b_apr,
        CASE WHEN pay_5 <= 0 THEN 1 WHEN pay_5 <= 2 THEN 2 ELSE 3 END AS b_may,
        CASE WHEN pay_4 <= 0 THEN 1 WHEN pay_4 <= 2 THEN 2 ELSE 3 END AS b_jun,
        CASE WHEN pay_3 <= 0 THEN 1 WHEN pay_3 <= 2 THEN 2 ELSE 3 END AS b_jul,
        CASE WHEN pay_2 <= 0 THEN 1 WHEN pay_2 <= 2 THEN 2 ELSE 3 END AS b_aug,
        CASE WHEN pay_0 <= 0 THEN 1 WHEN pay_0 <= 2 THEN 2 ELSE 3 END AS b_sep
    FROM stg_clients
),
pairs AS (
    SELECT '2005-04-01' AS from_month, '2005-05-01' AS to_month, b_apr AS from_order, b_may AS to_order FROM buckets
    UNION ALL SELECT '2005-05-01', '2005-06-01', b_may, b_jun FROM buckets
    UNION ALL SELECT '2005-06-01', '2005-07-01', b_jun, b_jul FROM buckets
    UNION ALL SELECT '2005-07-01', '2005-08-01', b_jul, b_aug FROM buckets
    UNION ALL SELECT '2005-08-01', '2005-09-01', b_aug, b_sep FROM buckets
),
counts AS (
    SELECT from_month, to_month, from_order, to_order, COUNT(*) AS customers
    FROM pairs
    GROUP BY from_month, to_month, from_order, to_order
)
SELECT
    from_month,
    to_month,
    CASE from_order WHEN 1 THEN 'Current' WHEN 2 THEN '1-2 months late' ELSE '3+ months late' END AS from_bucket,
    CASE to_order   WHEN 1 THEN 'Current' WHEN 2 THEN '1-2 months late' ELSE '3+ months late' END AS to_bucket,
    from_order,
    to_order,
    customers,
    ROUND(customers * 1.0 / SUM(customers) OVER (PARTITION BY from_month, from_order), 4) AS roll_rate
FROM counts;
