-- 04_features.sql
-- Model-ready feature table, one row per customer. The notebook reads this view.
-- Sex and marital status are kept out of the model on purpose (see README).

DROP VIEW IF EXISTS v_features;
CREATE VIEW v_features AS
WITH ratios AS (
    SELECT
        *,
        -- Share of the previous statement paid this month, capped at 100%.
        -- A statement of zero or less means nothing was owed: treat as paid in full.
        CASE WHEN bill_amt2 <= 0 THEN 1.0 ELSE MIN(pay_amt1 * 1.0 / bill_amt2, 1.0) END AS r_sep,
        CASE WHEN bill_amt3 <= 0 THEN 1.0 ELSE MIN(pay_amt2 * 1.0 / bill_amt3, 1.0) END AS r_aug,
        CASE WHEN bill_amt4 <= 0 THEN 1.0 ELSE MIN(pay_amt3 * 1.0 / bill_amt4, 1.0) END AS r_jul,
        CASE WHEN bill_amt5 <= 0 THEN 1.0 ELSE MIN(pay_amt4 * 1.0 / bill_amt5, 1.0) END AS r_jun,
        CASE WHEN bill_amt6 <= 0 THEN 1.0 ELSE MIN(pay_amt5 * 1.0 / bill_amt6, 1.0) END AS r_may
    FROM stg_clients
)
SELECT
    id,
    limit_bal,
    age,
    education,
    -- Latest (September) repayment status, binned like a scorecard characteristic.
    -- 2 and 3+ months late are merged: their default rates are close (69% vs 72%)
    -- and separate levels gave a non-monotone coefficient.
    CASE
        WHEN pay_0 <= 0 THEN 'Current'
        WHEN pay_0 = 1 THEN '1 month late'
        ELSE '2+ months late'
    END AS latest_status,
    MAX(0, pay_0, pay_2, pay_3, pay_4, pay_5, pay_6) AS worst_delay_6m,
    (pay_0 >= 1) + (pay_2 >= 1) + (pay_3 >= 1)
        + (pay_4 >= 1) + (pay_5 >= 1) + (pay_6 >= 1) AS months_late_6m,
    -- Utilization = statement / limit, clipped to 0-1.5 (credit balances
    -- give negatives; the 99th percentile is about 1.23).
    MIN(MAX(bill_amt1 * 1.0 / limit_bal, 0.0), 1.5) AS utilization,
    MIN(MAX((bill_amt1 + bill_amt2 + bill_amt3 + bill_amt4 + bill_amt5 + bill_amt6)
            / 6.0 / limit_bal, 0.0), 1.5) AS avg_utilization_6m,
    r_sep AS pay_ratio,
    (r_sep + r_aug + r_jul + r_jun + r_may) / 5.0 AS avg_pay_ratio_5m,
    -- Months with no balance owed. Needed because the ratio rule above scores
    -- an inactive account as "paid in full": customers with no balance on all
    -- five earlier statements default at 31%, against 11% for active full payers.
    (bill_amt1 <= 0) + (bill_amt2 <= 0) + (bill_amt3 <= 0)
        + (bill_amt4 <= 0) + (bill_amt5 <= 0) + (bill_amt6 <= 0) AS months_no_balance_6m,
    default_next_month
FROM ratios;
