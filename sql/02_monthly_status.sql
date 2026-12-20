-- 02_monthly_status.sql
-- Unpivot the six months (Apr-Sep 2005) into one row per customer per month.
-- This is the fact table behind the monthly risk pack.

DROP VIEW IF EXISTS v_monthly_status;
CREATE VIEW v_monthly_status AS
WITH months AS (
    SELECT id, limit_bal, '2005-04-01' AS month_start, pay_6 AS pay_status, bill_amt6 AS bill_amt, pay_amt6 AS pay_amt FROM stg_clients
    UNION ALL
    SELECT id, limit_bal, '2005-05-01', pay_5, bill_amt5, pay_amt5 FROM stg_clients
    UNION ALL
    SELECT id, limit_bal, '2005-06-01', pay_4, bill_amt4, pay_amt4 FROM stg_clients
    UNION ALL
    SELECT id, limit_bal, '2005-07-01', pay_3, bill_amt3, pay_amt3 FROM stg_clients
    UNION ALL
    SELECT id, limit_bal, '2005-08-01', pay_2, bill_amt2, pay_amt2 FROM stg_clients
    UNION ALL
    SELECT id, limit_bal, '2005-09-01', pay_0, bill_amt1, pay_amt1 FROM stg_clients
)
SELECT
    id,
    month_start,
    pay_status,
    CASE
        WHEN pay_status = -2 THEN 'No consumption'
        WHEN pay_status = -1 THEN 'Paid duly'
        WHEN pay_status =  0 THEN 'Revolving credit'
        WHEN pay_status =  1 THEN '1 month late'
        ELSE pay_status || ' months late'
    END AS status_detail,
    -- 1 and 2 months late are combined: status 1 is almost only recorded in
    -- September (3,688 customers vs 0-28 in Apr-Aug), and customers move from
    -- current straight to 2 months late in earlier months.
    CASE
        WHEN pay_status <= 0 THEN 'Current'
        WHEN pay_status <= 2 THEN '1-2 months late'
        ELSE '3+ months late'
    END AS delinquency_bucket,
    CASE
        WHEN pay_status <= 0 THEN 1
        WHEN pay_status <= 2 THEN 2
        ELSE 3
    END AS bucket_order,
    CASE WHEN pay_status >= 1 THEN 1 ELSE 0 END AS is_delinquent,
    bill_amt,
    pay_amt,
    ROUND(bill_amt * 1.0 / limit_bal, 4) AS utilization
FROM months;
