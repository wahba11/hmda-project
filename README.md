# U.S. Mortgage Lending 2020–2025: A Four-State Analysis (HMDA, Python + SQL Server)

> **Status:** v1 complete. Python pipeline, SQL Server load, SQL views and a two-page Power BI dashboard are done and reconciled against each other. Next steps are in the [Roadmap](#roadmap).

## Overview

How did mortgage lending change in New Jersey, Ohio, Florida and Texas between 2020 and 2025, when interest rates went from historic lows to more than 6%?

This project takes the public **HMDA** (Home Mortgage Disclosure Act) data, **23,324,280 raw records** across 24 state-year files, and builds an end-to-end workflow:

1. **Python** validates, filters and slims every file and writes a processing log.
2. **SQL Server** receives the cleaned data (15,821,741 records) with a row-by-row reconciliation against Python.
3. **SQL views** answer three questions: lending volume, denial rate and interest rate.
4. **Power BI** presents the results in a two-page dashboard.

## Dashboard

A two-page Power BI report (`reports/HMDA_Dashboard.pbix`) built in **Import mode** on one 24-row view, `vw_state_year_summary` (one row per state and year). The state slicer is synchronised across both pages.

![Dashboard page 1: Market Volume](reports/dashboard_page1.png)

![Dashboard page 2: Denial Rate and Interest Rates](reports/dashboard_page2.png)

- **Page 1, Market Volume:** total records, originated loans, overall denial rate, and records by state and year.
- **Page 2, Denial Rate & Interest Rates:** weighted average interest rate, denial rate by state and year, and average interest rate by state and year.

**Design decisions**

- **Ratios are computed from sums, never by averaging ratios.** Averaging the 24 state-year values would give a denial rate of 15.12% and an interest rate of 5.01%. The correct values, weighting by volume, are **15.28%** and **4.31%**.
  ```
  Denial Rate = DIVIDE( SUM(denied_count), SUM(decided_count) )

  Avg Interest Rate (Weighted) =
      DIVIDE(
          SUMX( state_year_summary, state_year_summary[avg_interest_rate] * state_year_summary[loan_count] ),
          SUM( state_year_summary[loan_count] )
      )
  ```
- **Straight lines with markers.** The data is annual, so smoothing would draw values between years that do not exist.
- **The dashboard reconciles with SQL.** All years and states: 15,821,741 records, 8,399,140 originated loans, 15.28% denial rate. With New Jersey selected: 1,873,249 records, 1,002,990 originated loans, 13.86% denial rate, 4.07% average rate.

To open the report, use Power BI Desktop. The 24 rows are stored inside the file; refreshing needs access to the SQL Server database.

## Key findings

All numbers are descriptive. They show *what happened*, not *why*.

1. **Volume peaked in 2021 and bottomed in 2023 in all four states**, falling between 58.5% (Texas) and 71.9% (New Jersey).
2. **Interest rates roughly doubled.** The average rate on originated loans was about 3.1–3.2% in 2020 (low point of 2.9–3.0% in 2021) and 6.2–6.7% in 2023–2025.
3. **The denial rate jumped in 2022 in every state** (by 2.2 to 3.6 percentage points versus 2021) and eased in 2023, even though rates kept rising that year. **Florida had the highest denial rate in every year** (16.4–19.5%) and **Ohio the lowest** (11.6–15.0%).
4. **Florida recovered the least**: +3.4% in records from 2023 to 2025, versus +11.6% in Texas, +21.3% in New Jersey and +22.2% in Ohio. Its average rates were *lower* than New Jersey's and Ohio's in 2023–2025, so interest rates alone do not explain the gap. Explaining it is left as an open question (see Roadmap).

### Records in scope, by state and year
| State | 2020 | 2021 | 2022 | 2023 | 2024 | 2025 |
|---|---:|---:|---:|---:|---:|---:|
| New Jersey | 531,780 | 560,558 | 263,683 | 157,409 | 168,877 | 190,942 |
| Ohio | 588,211 | 633,877 | 348,671 | 227,259 | 249,646 | 277,697 |
| Florida | 1,345,240 | 1,490,731 | 858,398 | 573,018 | 579,494 | 592,521 |
| Texas | 1,545,831 | 1,591,556 | 957,136 | 660,751 | 690,883 | 737,572 |

| State | Peak (2021) | Trough (2023) | Drop 2021→2023 | Change 2023→2025 |
|---|---:|---:|---:|---:|
| New Jersey | 560,558 | 157,409 | −71.9% | +21.3% |
| Ohio | 633,877 | 227,259 | −64.1% | +22.2% |
| Florida | 1,490,731 | 573,018 | −61.6% | +3.4% |
| Texas | 1,591,556 | 660,751 | −58.5% | +11.6% |

### Denial rate (%)
| State | 2020 | 2021 | 2022 | 2023 | 2024 | 2025 |
|---|---:|---:|---:|---:|---:|---:|
| New Jersey | 12.68 | 13.14 | 16.73 | 15.02 | 14.61 | 14.18 |
| Ohio | 11.64 | 12.09 | 14.98 | 13.38 | 13.69 | 13.60 |
| Florida | 16.37 | 16.60 | 19.49 | 18.52 | 18.77 | 19.11 |
| Texas | 13.68 | 14.35 | 16.58 | 14.41 | 14.10 | 15.10 |

### Average interest rate on originated loans (%)
| State | 2020 | 2021 | 2022 | 2023 | 2024 | 2025 |
|---|---:|---:|---:|---:|---:|---:|
| New Jersey | 3.07 | 2.87 | 4.52 | 6.55 | 6.58 | 6.41 |
| Ohio | 3.17 | 2.96 | 4.70 | 6.67 | 6.62 | 6.45 |
| Florida | 3.17 | 2.97 | 4.62 | 6.48 | 6.40 | 6.23 |
| Texas | 3.17 | 2.97 | 4.75 | 6.45 | 6.35 | 6.16 |

## Data

- **Source:** HMDA Data Browser, CFPB / FFIEC (<https://ffiec.cfpb.gov/data-browser/>). Public data, one file per state and year, all fields (99 columns).
- **States and years:** New Jersey, Ohio, Florida, Texas; 2020–2025.
- **Scope (8 filter rules):** first-lien, principal-residence, site-built, 1–4 unit homes, not reverse mortgages, not open-end lines of credit, not business or commercial purpose, and loan purpose = home purchase, refinance or cash-out refinance. The filters keep 67.8% of the raw records.
- **Raw data is not included** in this repository because of its size. The 24 cleaned files total about 4 GB.

### Definitions

- **Record:** one HMDA record that meets the scope above. It includes every action type (originated, denied, withdrawn, closed, purchased loans, preapprovals), so it is *not* the same as the number of loans made.
- **Denial rate:** denied ÷ (originated + approved-but-not-accepted + denied) × 100. Withdrawn and incomplete files, purchased loans and preapprovals are excluded from the denominator.
- **Average interest rate:** mean `interest_rate` of originated loans (`action_taken = 1`) with 0 < rate ≤ 15. This excludes 4,837 of 8,399,140 originated loans (0.06%) that are `NA`, `Exempt` or implausible.

## Approach

```
HMDA Data Browser (24 CSV files, 99 columns)
        │
        ▼
Python / pandas ── check the 99 expected columns ── apply 8 scope filters
        │          drop 44 columns ── log rows before/after
        ▼
24 clean CSV files (55 columns, 15,821,741 rows, ~4 GB)
        │
        ▼
SQL Server staging table (BULK INSERT, all columns as text)
        │          reconciliation: SQL rows = Python rows for all 24 files
        ▼
SQL views (volume, denial rate, interest rate, state-year summary)
        │
        ▼
Power BI dashboard (2 pages, Import mode)
```

## Data quality findings

Profiling the staging table in SQL (15.8 million rows) showed:

- **Two kinds of "missing":** blank values and the text `NA` / `Exempt` / `1111` (for example `NA` in 39% of `debt_to_income_ratio` values).
- **Numbers in scientific notation** (`1.0005E7`, `8.9E-4`) that `TRY_CAST(... AS DECIMAL)` silently turns into `NULL`. They must be parsed through `FLOAT`.
- **Impossible values:** interest rates up to 5,125%, loan terms up to 3,660 months, property value `2,147,483,647` (the integer maximum), loan-to-value up to 29.5 million percent, total loan costs above 110 billion dollars, negative incomes.
- **Zeros that mean "unknown"** in census-tract fields (for example 403,802 zeros in median housing age).
- **Coded values hiding inside columns:** age `8888` / `9999`, denial reason `10` = not applicable.
- **Consistency checks that passed:** denial reasons appear only with denials and denied preapprovals; interest rates appear only for originated, approved-not-accepted and purchased loans (and some approved preapprovals), never for denied or withdrawn applications.

Range rules were drafted and sized (`sql/01_setup_and_load.sql`, last section). **So far only the interest-rate rule is applied in the views**; the other rules are documented for the next version.

## Repository structure

```
hmda-project/
├── README.md
├── PROJECT_LOG.md                  # chronological log, decisions, issues and fixes
├── python/
│   ├── config.py                   # expected columns, columns to drop, filter rules
│   ├── 01_explore_nj.ipynb         # pilot on New Jersey 2024-2025
│   └── 02_pipeline.ipynb           # clean_state_year() and the 24-file loop
├── sql/
│   ├── 01_setup_and_load.sql       # database, staging table, BULK INSERT, reconciliation, profiling
│   ├── 02_views.sql                # six analysis views
│   └── 03_exploration_queries.sql  # row counts and the 2021 to 2023 drop
├── docs/
│   └── data_processing_log.csv     # rows before/after for each of the 24 files
└── reports/
    ├── HMDA_Dashboard.pbix         # Power BI report
    ├── dashboard_page1.png
    └── dashboard_page2.png
```

## How to reproduce

1. Download the 24 files from the HMDA Data Browser (filter by state, all fields, no other filters) and save them as `state_NJ_2024.csv`, and so on.
2. Install Python with `pandas`, then edit the paths in `python/02_pipeline.ipynb` and run it. It writes the clean files to a `clean/` folder.
3. In SQL Server run `sql/01_setup_and_load.sql` section by section. Edit the folder path in the `BULK INSERT` loop first. The reconciliation query should return `diff = 0` for all 24 rows and a total of 15,821,741.
4. Run `sql/02_views.sql`, then `SELECT * FROM vw_state_year_summary`.
5. Open `reports/HMDA_Dashboard.pbix` in Power BI Desktop. To refresh it, point the data source at your own SQL Server and the `HMDA` database.

Tested with Python 3.14, pandas, and SQL Server 2025 Developer Edition on a 16 GB laptop.

## Limitations

- HMDA records are what lenders reported. They are not the whole mortgage market, and four states are not the U.S.
- Everything here is **descriptive**. For example, the denial-rate jump in 2022 coincides with rising rates, but this analysis does not show that one caused the other.
- Public HMDA data has **no credit scores** (only the scoring model used), and race is "not available" in about 27% of records, so fairness analysis needs very careful framing. It has not been done yet.
- Volume is measured in records, which include purchased loans (about 14% of records).
- Averages can hide skew. The median is planned (New Jersey 2024: mean 6.58%, median 6.63%).
- The dashboard shows a snapshot of 24 aggregated rows, not record-level data, so it cannot be filtered by loan type, purpose or lender.

## Roadmap

- [x] Power BI dashboard v1 (volume, denial rate, interest rate by state and year)
- [ ] Apply all quality rules and build a typed fact table with lookup tables
- [ ] Denial reasons and loan type (FHA / VA / conventional) to explore Florida's pattern
- [ ] Median interest rate, loan-to-income and debt-to-income buckets
- [ ] Lender concentration by state
- [ ] Dashboard v2: median interest rate, a matrix of rates by state and year, drill-down by loan type

## Skills demonstrated

Python (pandas, validation, reusable pipeline with a separate config), SQL Server (BULK INSERT, CTEs, window functions, conditional aggregation, views, `TRY_CAST`), data profiling and quality rules, reconciliation between tools, Power BI (Import mode, DAX measures, ratio-of-sums logic), and careful, non-causal interpretation of results.

## Author

**Ahmed Abdelghany**, Data Analyst / BI Analyst. [LinkedIn](https://www.linkedin.com/in/ahmed-abdelghany-912b5097) · [GitHub](https://github.com/wahba11)

*Acknowledgment: the SQL setup and profiling scripts and the first drafts of this README and the project log were prepared with AI assistance (Claude). The queries, the dashboard and the checks were done by the author, and every figure was verified by reconciliation between Python, SQL Server and Power BI.*
