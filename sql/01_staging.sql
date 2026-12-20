-- 01_staging.sql
-- One row per customer: clean the undocumented codes and add readable labels.
-- Source table raw_clients is loaded untouched by scripts/build_database.py.

DROP VIEW IF EXISTS stg_clients;
CREATE VIEW stg_clients AS
SELECT
    id,
    limit_bal,
    CASE sex WHEN 1 THEN 'Male' WHEN 2 THEN 'Female' END AS sex,
    CASE education
        WHEN 1 THEN 'Graduate school'
        WHEN 2 THEN 'University'
        WHEN 3 THEN 'High school'
        ELSE 'Other'            -- 4 = others; 0, 5 and 6 are not in the documentation (345 rows)
    END AS education,
    CASE marriage
        WHEN 1 THEN 'Married'
        WHEN 2 THEN 'Single'
        ELSE 'Other'            -- 3 = others; 0 is not in the documentation (54 rows)
    END AS marriage,
    age,
    CASE
        WHEN age < 30 THEN '21-29'
        WHEN age < 40 THEN '30-39'
        WHEN age < 50 THEN '40-49'
        WHEN age < 60 THEN '50-59'
        ELSE '60+'
    END AS age_band,
    CASE
        WHEN limit_bal <  50000 THEN 'Under 50k'
        WHEN limit_bal < 100000 THEN '50k-99k'
        WHEN limit_bal < 200000 THEN '100k-199k'
        WHEN limit_bal < 500000 THEN '200k-499k'
        ELSE '500k+'
    END AS limit_band,
    CASE
        WHEN limit_bal <  50000 THEN 1
        WHEN limit_bal < 100000 THEN 2
        WHEN limit_bal < 200000 THEN 3
        WHEN limit_bal < 500000 THEN 4
        ELSE 5
    END AS limit_band_order,
    -- Repayment status by month: pay_0 = Sep 2005, pay_2 = Aug ... pay_6 = Apr.
    -- (The source has no pay_1.) -2 = no consumption, -1 = paid duly,
    -- 0 = revolving credit, 1..8 = months of payment delay. -2 and 0 are
    -- not in the official documentation; labels follow common usage.
    pay_0, pay_2, pay_3, pay_4, pay_5, pay_6,
    -- Bill statement by month: bill_amt1 = Sep ... bill_amt6 = Apr (NT$).
    bill_amt1, bill_amt2, bill_amt3, bill_amt4, bill_amt5, bill_amt6,
    -- Amount paid by month: pay_amt1 = Sep ... pay_amt6 = Apr (NT$).
    -- pay_amt(k) settles the previous statement, bill_amt(k+1): pay_amt1 equals
    -- bill_amt2 exactly for 4,066 customers but bill_amt1 for only 671.
    pay_amt1, pay_amt2, pay_amt3, pay_amt4, pay_amt5, pay_amt6,
    default_next_month
FROM raw_clients;
