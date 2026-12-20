# Power BI build guide: credit card portfolio risk monitor

Build the report in **Power BI Desktop** (free, Windows) from the CSVs in `data/processed/`.
Run `scripts/build_database.py` and the notebook first so the files exist.
Save the report as `powerbi/credit_risk_monitor.pbix` and put page screenshots in `powerbi/screenshots/`.

## 1. Import the tables

*Home → Get data → Text/CSV*, one file at a time, then *Transform data* to check types.

| Table | File | Rows | Grain | Type fixes |
|---|---|---|---|---|
| `dim_customer` | `dim_customer.csv` | 30,000 | one row per customer | `id` whole number |
| `fact_monthly_status` | `fact_monthly_status.csv` | 180,000 | customer × month (Apr–Sep 2005) | `month_start` **Date**; `utilization` decimal |
| `scores` | `scores.csv` | 30,000 | one row per customer | `default_probability` decimal |
| `roll_rates` | `roll_rates.csv` | 40 | month pair × from-bucket × to-bucket | `from_month`, `to_month` **Date** |
| `model_metrics` | `model_metrics.csv` | 2 | one row per model | none |
| `model_coefficients` | `model_coefficients.csv` | 7 | one row per input | none |
| `fairness_by_group` | `fairness_by_group.csv` | 11 | one row per group value | none |

## 2. Model the data (star schema)

Create a month dimension: *Modeling → New table*:

```DAX
dim_month =
ADDCOLUMNS (
    DISTINCT ( SELECTCOLUMNS ( fact_monthly_status, "month_start", fact_monthly_status[month_start] ) ),
    "month_label", FORMAT ( [month_start], "MMM yyyy" )
)
```

Then in *Model view*:

| From (one side) | To (many side) | Cardinality | Cross-filter |
|---|---|---|---|
| `dim_customer[id]` | `fact_monthly_status[id]` | 1 : * | Single |
| `dim_month[month_start]` | `fact_monthly_status[month_start]` | 1 : * | Single |
| `dim_customer[id]` | `scores[id]` | 1 : 1 | (Power BI sets Both for 1 : 1) |

`roll_rates`, `model_metrics`, `model_coefficients` and `fairness_by_group` are small summary tables: leave them unrelated.

**Sort-by-column** (*select the column → Column tools → Sort by column*), so bands appear in order rather than alphabetically:

- `dim_customer[limit_band]` by `limit_band_order`
- `fact_monthly_status[delinquency_bucket]` by `bucket_order`
- `roll_rates[from_bucket]` by `from_order`; `roll_rates[to_bucket]` by `to_order`
- `dim_month[month_label]` by `month_start`

Hide the `*_order` columns and the key columns from report view once sorting is set.

## 3. Measures

Create a blank table called `_Measures` to hold them (*Enter data → OK*), then *New measure* for each. Format every rate as a percentage.

```DAX
Customers = DISTINCTCOUNT ( dim_customer[id] )

Delinquency Rate =
DIVIDE (
    CALCULATE ( COUNTROWS ( fact_monthly_status ), fact_monthly_status[is_delinquent] = 1 ),
    COUNTROWS ( fact_monthly_status )
)

Severe Delinquency Rate =
DIVIDE (
    CALCULATE ( COUNTROWS ( fact_monthly_status ), fact_monthly_status[bucket_order] = 3 ),
    COUNTROWS ( fact_monthly_status )
)

Total Balance = SUM ( fact_monthly_status[bill_amt] )

Avg Utilization = AVERAGE ( fact_monthly_status[utilization] )

-- Share of a from-bucket's customers that land in each to-bucket.
-- Keeps the from-bucket (and any month filter), removes the to-bucket filter.
Roll Rate =
DIVIDE (
    SUM ( roll_rates[customers] ),
    CALCULATE (
        SUM ( roll_rates[customers] ),
        ALLEXCEPT ( roll_rates, roll_rates[from_month], roll_rates[from_bucket], roll_rates[from_order] )
    )
)

Default Rate = AVERAGE ( scores[actual_default] )

Predicted Default Rate = AVERAGE ( scores[default_probability] )

Top 2 Decile Capture =
DIVIDE (
    CALCULATE ( SUM ( scores[actual_default] ), scores[risk_decile] >= 9 ),
    SUM ( scores[actual_default] )
)

Flagged Share = AVERAGE ( scores[flagged] )

Defaulters Caught at Cut-off =
DIVIDE (
    CALCULATE ( SUM ( scores[actual_default] ), scores[flagged] = 1 ),
    SUM ( scores[actual_default] )
)
```

## 4. Pages

### Page 1: Monthly risk pack

| Visual | Fields | Notes |
|---|---|---|
| 4 cards | `Customers`, `Delinquency Rate`, `Severe Delinquency Rate`, `Avg Utilization` | Visual-level filter `dim_month[month_label]` = Sep 2005 on the three rate cards |
| Line chart | Axis `dim_month[month_label]`; value `Delinquency Rate` | Add a text box: "September's jump is partly a coding change: status 1 (one month late) is almost only recorded in September." |
| Clustered bar | Axis `dim_customer[limit_band]`; values `Delinquency Rate` (Sep filter) and `Default Rate` | Repeat for `age_band` and `education`, or use a field parameter to switch the segment |
| Matrix: roll rates | Rows `roll_rates[from_bucket]`; columns `roll_rates[to_bucket]`; value `Roll Rate` | Conditional formatting → background colour, one-hue blue scale. Add a slicer on `roll_rates[from_month]` |
| Table: top risk segments | `dim_customer[limit_band]`, `dim_customer[age_band]`, `Customers`, `Default Rate` | Sort by `Default Rate` descending; visual-level filter `Customers` ≥ 200 so tiny groups don't top the list |

### Page 2: Model

Add a **page-level filter `scores[split]` = test** so every number on this page is out-of-sample.

| Visual | Fields | Notes |
|---|---|---|
| Table | `model_metrics` (model, AUC, Gini, KS) | Logistic regression is the scoring model; the forest is the benchmark |
| Line and clustered column chart | Axis `scores[risk_decile]`; columns `Default Rate`; line `Predicted Default Rate` | **Turn off the secondary y-axis** (Format → Y-axis → Secondary → off) so both share one 0–100% scale; turn off the line, keep markers |
| 3 cards | `Top 2 Decile Capture`, `Flagged Share`, `Defaulters Caught at Cut-off` | Expect about 49.5%, 40.6% and 70.0% on the test set |
| Table | `model_coefficients` (input, coefficient, odds_ratio) | Sort by absolute coefficient, as in the notebook |
| Table | `fairness_by_group` (group, value, customers, false_negative_rate, false_positive_rate) | Conditional formatting on the two rates |

## 5. Check before publishing

- Card values match the notebook (`data/processed/model_summary.json`): test AUC 0.758, top-two-decile capture 49.5%.
- `Delinquency Rate` by month reads 10.3%, 9.9%, 11.7%, 14.0%, 14.8%, 22.7% (Apr–Sep), the same as `v_kpi_portfolio_monthly` in SQL.
- Each row of the roll-rate matrix sums to 100%.
- Screenshots of both pages saved to `powerbi/screenshots/` and linked from the main README.
