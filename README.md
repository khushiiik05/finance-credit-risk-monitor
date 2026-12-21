# Credit card portfolio risk monitor

A monthly credit-risk pack and a default-prediction model for a 30,000-customer credit card portfolio, built with **SQL (SQLite), Python (pandas, scikit-learn) and Power BI**.

## Business problem

A bank's credit-risk team needs to know **which customers are most likely to default next month** and what to do about it. The deliverables answer three questions:

1. How is the portfolio's delinquency moving, and which segments carry the most risk? (SQL + Power BI risk pack)
2. Can repayment history rank customers by default risk well enough to act on? (logistic regression)
3. Who should the team contact early, and how many defaults would that reach? (cut-off and risk deciles)

## Data

| | |
|---|---|
| Source | [UCI Default of Credit Card Clients](https://archive.ics.uci.edu/dataset/350/default+of+credit+card+clients) (`scripts/download_data.py` fetches it and records a SHA-256 in `data/raw/MANIFEST.json`) |
| Licence | CC BY 4.0 |
| Credit | Yeh, I. (2009). *Default of Credit Card Clients* [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C55S3H. Changes: undocumented category codes regrouped and features derived in SQL; the raw file is not modified. |
| Size | 30,000 customers, 23 attributes + default flag; 22.1% default next month (6,636 customers) |
| Coverage | Taiwan, April to September 2005, amounts in NT$: six months of repayment status, statement and payment amounts, plus credit limit and demographics |

**Known issues in the data (and what was done):**

- **The repayment-status codes aren't consistent from month to month.** Status 1 ("one month late") appears for 3,688 customers in September but for 0 to 28 customers in April to August. In those months, customers move from current straight to "two months late". → One and two months late are combined into a single **1-2 months late** bucket for trends and roll rates, and the September jump in delinquency is flagged as partly a coding change.
- **Undocumented codes:** repayment status -2 and 0 are not in the official documentation (commonly read as "no consumption" and "revolving credit"); EDUCATION 0, 5, 6 (345 rows) and MARRIAGE 0 (54 rows) are undefined. → Grouped as "Other".
- **Which payment pays which bill is not documented.** The data shows that the payment in month *k* settles the statement from the month before: `pay_amt1` equals `bill_amt2` exactly for 4,066 customers but `bill_amt1` for only 671. → Payment ratios use payment *k* ÷ statement *k+1*.
- **No balance is not the same as paying in full.** Customers with no balance on all five earlier statements default at 31%, against 11% for active customers who pay in full. → A `months_no_balance_6m` feature separates them.

## Approach

1. **SQL** (`sql/`, run in order): load the raw file untouched, clean codes in a staging view, unpivot to a customer × month table, compute month-to-month roll rates, build the model-ready feature view (`v_features`) and KPI views.
2. **Python** (`notebooks/credit_risk_model.ipynb`): data checks; choose inputs by cross-validation (simplest set within one standard error of the best); fit a **logistic regression** and a depth-limited random forest; choose a cut-off from a cost assumption on training data only; check error rates by sex, age and education; score every customer.
3. **Power BI** (`powerbi/credit_risk_monitor.pbix`): star schema over the exported tables, DAX measures, and two pages: a monthly risk pack and a model page.

**The model:** a logistic regression on six inputs: worst delay and number of late months in the last six, September status (current / 1 month late / 2+ months late), utilization, months with no balance, and credit limit (log scale). **Sex, marital status, age and education are left out.** Sex and marital status are protected grounds and were never considered. In cross-validation, age added under 0.001 AUC and education about 0.001, both within the noise between folds, so neither earned a place.

## Key findings

1. **Recent repayment history drives risk.** Customers 2+ months late in September default at **70%**, against **14%** for current customers. In the model, that status multiplies the odds of default by **4.5**.
2. **The portfolio deteriorated across the six months.** Delinquency rose from **9.9% in May to 14.8% in August** (22.7% in September, partly the coding change above). Total balances grew **32%** and average utilization rose from **32% to 42%** between April and September.
3. **The model ranks risk well and its probabilities are realistic.** On the 7,500 held-out customers: **AUC 0.758, Gini 0.515, KS 0.404**. The **top two risk deciles hold 49.5% of defaults among 20% of customers**, and predicted and actual default rates track each other in every decile (top decile 72% predicted, 68% actual).

| ROC curves (test set) | Actual vs predicted default by decile (test set) |
|---|---|
| ![ROC curves](notebooks/figures/roc_curves.png) | ![Default rate by risk decile](notebooks/figures/deciles.png) |

A depth-limited random forest reached AUC 0.770 (+0.012). A gain that small does not justify replacing a model that fits on one page and that a credit committee can check line by line, so the logistic regression is the scoring model.

## Power BI dashboard

**Page 1: Monthly risk pack.** Delinquency trend, roll rates between delinquency buckets, risk by credit limit band, and the riskiest customer segments.

![Monthly risk pack](powerbi/screenshots/risk_pack.png)

**Page 2: Model.** Test-set performance, actual vs predicted default by risk decile, the model's inputs ranked by strength, and error rates by group.

![Model page](powerbi/screenshots/model.png)

## Recommendation

**Each month, call the top two risk deciles early, before the next payment is due.** In the test set that is 20% of customers (about 6,000 a month at portfolio scale) and reaches **822 of 1,659 defaulters (49.5%)**; 54.8% of the customers contacted would otherwise default.

- If the team can make more calls: the cost-based cut-off (probability ≥ 0.16, assuming a missed default costs five times a needless call) flags 40.6% of customers and catches **70.0%** of defaulters.
- **Use the scores for outreach, not for cutting limits yet.** Error rates are equal by sex, but customers aged 21-29 get more needless calls (37.4% of non-defaulters flagged, against about 29% for ages 30-49), through their lower limits and patchier histories. That is acceptable for a courtesy call but needs a fuller review before any use in credit decisions. Track it in the monthly pack.

## Limitations and next steps

- **A single 2005 snapshot from Taiwan:** six months of history, one cohort, no economic data. Treat this as a model portfolio, not a picture of Canadian credit today. The results show the method, not today's risk levels.
- **The prediction covers one month only**, and there's no loss data, so the 5:1 cost ratio is an assumption. A bank would replace it with its own collection costs and loss-given-default figures.
- **Performance comes from one train/test split.** Fold-to-fold AUC varies by about ±0.007, so differences smaller than that aren't meaningful.
- **Roll rates and the September trend** inherit the status-coding issue described under Data.
- **Next steps:**
  - Track population stability month to month.
  - Try scorecard-style binning (weight of evidence) to close some of the gap to the forest.
  - Add a Bank of Canada rates page (Valet API), labelled illustrative.
  - Write the one-page memo (`memo.pdf`).

## How to run it

Needs Python 3.11+ (built on 3.12.10). Power BI Desktop runs on Windows only.

```bash
python -m venv .venv
.venv\Scripts\activate            # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt

python scripts/download_data.py   # fetch the UCI file into data/raw/
python scripts/build_database.py  # SQLite load, SQL views, checks, Power BI exports
jupyter nbconvert --to notebook --execute --inplace notebooks/credit_risk_model.ipynb
```

Or open the notebook in Jupyter and run all cells. Then open `powerbi/credit_risk_monitor.pbix` in Power BI Desktop to see the report.

The large tables in `data/processed/` (`fact_monthly_status.csv`, `dim_customer.csv`, `scores.csv`) are not stored in the repo: the two scripts and the notebook recreate them. Every step can be re-run safely, and results are reproducible (`random_state=42`).

## Repo layout

```
finance-credit-risk-monitor/
  README.md
  requirements.txt
  scripts/
    download_data.py        fetch + checksum the raw data
    build_database.py       load to SQLite, run sql/, check, export
  data/
    raw/                    MANIFEST.json only (the download itself is git-ignored)
    processed/              small model outputs: metrics, coefficients, fairness, roll rates
                            (the large tables are git-ignored and rebuilt by the scripts)
  sql/
    01_staging.sql          code cleaning and labels
    02_monthly_status.sql   customer x month table, delinquency buckets
    03_roll_rates.sql       month-to-month roll rates
    04_features.sql         model-ready feature view
    05_kpis.sql             portfolio and segment KPI views
  notebooks/
    credit_risk_model.ipynb data checks, models, cut-off, fairness, scoring
    figures/                charts used in this README
  powerbi/
    credit_risk_monitor.pbix  the Power BI report (data included, opens without running the scripts)
    screenshots/            images of the two report pages
```
