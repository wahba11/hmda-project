# Project Log: HMDA Four-State Mortgage Analysis

A chronological record of what was done, what was decided and why, what went wrong and how it was fixed, and what is still open. Dates are approximate (December 2026).

## Timeline

### Phase 0: Scoping and data download (Dec 4)
- Chose the HMDA public dataset as a portfolio project with a finance and banking angle.
- Planned stack: Python for cleaning, SQL Server for storage and analysis, Power BI for reporting, GitHub for publishing.
- Piloted on **New Jersey 2024 (323,940 rows) and 2025 (370,769 rows)**; both files have **99 columns**.
- Downloaded the data dictionary and marked, row by row in an Excel copy, the columns to drop (24 red, 6 yellow).

### Phase 1: Pilot on New Jersey (Dec 4-5)
- Compared the column names of the two years: identical names, identical order.
- Defined the scope: 8 filter rules (see Decisions). Tested them on New Jersey: **168,877 rows (2024) and 190,942 rows (2025), 55 columns**.
- Dropped 44 columns in total: the 30 marked in the dictionary, 7 near-empty or not applicable ones (manufactured-home fields, multifamily affordable units, `aus-3` to `aus-5`, `total_points_and_fees`), and 7 more after filtering because they became constant (the six filter columns plus `derived_dwelling_category`).

### Phase 2: Reusable pipeline (Dec 5)
- Moved the lists into `config.py` and the steps into `clean_state_year(path, state, year)`: read as text, validate the 99 columns (stop with a clear error if they differ), filter, drop columns, record row counts, save a clean CSV.
- Ran it on **24 files** (NJ, OH, FL, TX x 2020-2025). Every file passed the column check. Result: **23,324,280 to 15,821,741 rows** (see Appendix A).
- The 24 clean files total 3.98 GB.

### Phase 3: Load into SQL Server (Dec 5)
- SQL Server 2025 Developer Edition (no database size limit), recovery model `SIMPLE`, SQL Server memory capped at 8 GB on a 16 GB laptop.
- Created a **staging table** with all 55 columns as text (hyphens in names replaced by underscores) and loaded the 24 files with `BULK INSERT` in a loop.
- **Reconciliation:** SQL row counts match the Python report for **all 24 state-years (difference = 0)**. Total = 15,821,741.

### Phase 4: Profiling and quality rules (Dec 5-6)
- One pass over the staging table listed every value of 30 coded columns and classified 19 numeric columns as blank / `NA` / `Exempt` / numeric / other.
- Found that the odd text values (830 in `loan_amount`, 212 in `rate_spread`) are **numbers in scientific notation**.
- Found impossible values (see README, *Data quality findings*) and sized 24 candidate range rules by counting the rows each would touch.
- Cross-checks: denial reasons appear only with `action_taken` 3 and 7; interest rates only with 1, 2, 6 and some 8; `co_applicant_sex` and `co_applicant_age` disagree about "no co-applicant" in about 0.9% of rows.

### Phase 5: Analysis in SQL (Dec 7-10)
Written by the author, one question at a time, each checked against a known number:
1. Records per state and year (matches the Python report).
2. Distribution of `action_taken` (originated 53.09%, withdrawn 15.38%, purchased 13.92%, denied 10.00%).
3. Drop in records from 2021 to 2023: NJ 71.9%, OH 64.1%, FL 61.6%, TX 58.5%.
4. Denial rate by state and year (NJ 2024 = 14.61%, NJ 2025 = 14.18%).
5. Average interest rate on originated loans by state and year (NJ 2024 = 6.58% on 84,139 loans).

### Phase 6: Views (Dec 10-12)
Six views in `sql/02_views.sql`: `vw_actions_percentages`, `vw_actions_by_state_year`, `vw_denial_rate_by_state_year`, `vw_avg_interest_by_state_year`, `vw_all_actions_by_state_year` (one column per decision) and `vw_state_year_summary` (one row per state-year, 24 rows). Year is cast to `SMALLINT` so BI tools treat it as a number.

### Phase 7: Power BI dashboard (Dec 12-21)
- Connected Power BI Desktop to the `HMDA` database in **Import mode** and loaded only `vw_state_year_summary` (24 rows). The 15.8-million-row staging table was deliberately not loaded.
- **Page 1, Market Volume:** cards for total records, originated loans and denial rate; line chart of records by state and year; state slicer.
- **Page 2, Denial Rate & Interest Rates:** card for the weighted average interest rate; line charts for denial rate and average interest rate by state and year; slicer synchronised with page 1.
- Created two measures: `Denial Rate` (sum of denied divided by sum of decided) and `Avg Interest Rate (Weighted)` (weighted by loan count).
- Reconciled the dashboard with SQL (see Validation checks), then fixed formatting: thousands separators, straight lines with markers, page titles and names.

## Decisions

| Decision | Reason |
|---|---|
| States: NJ, OH, FL, TX | Four different markets; NJ was the pilot. New York was considered and left out (much larger, overlaps NJ's metro area, and the NJ files were already downloaded). |
| Scope: first lien, principal residence, 1-4 units, site-built, purchase / refinance / cash-out | Like-for-like comparison. Tested on NJ 2024: removing the lien filter adds 13,730 records (+8.1%) but second-lien loans differ sharply (median rate 8.625% vs 6.625%, median amount $65k vs $405k, denial rate 34.1% vs 14.5%). Removing the occupancy filter adds 9,174 records (+5.4%) and investment loans carry higher rates (median 7.281% vs 6.625%). |
| Rule `= "2"` for the three yes/no filters | Conservative: records marked `Exempt` (1111) are excluded (about 1.5% of rows). Documented as a limitation. |
| Clean and filter in Python, then `BULK INSERT` | Python validates structure before loading (a shifted column would otherwise load silently); `BULK INSERT` is much faster than `to_sql` for about 16M rows. |
| Staging table kept as text | Conversion rules need to be explicit (`NA`, `Exempt`, scientific notation, sentinel values). |
| Invalid values become `NULL`, rows are not deleted | Keeps the record in volume counts without polluting averages. |
| Denial-rate denominator = originated + approved-not-accepted + denied | Standard decision base; excludes withdrawn, incomplete, purchased and preapproval records. |
| Interest rate only on originated loans, 0 < rate <= 15 | Rates are absent for denied and withdrawn applications; values outside the range are data-entry errors. |
| Power BI in Import mode on the 24-row summary view | A snapshot of aggregated rows keeps the file small and fast; DirectQuery would rescan 15.8 million rows on every click. |
| Ratios as ratio of sums (DAX measures), not averages of columns | Averaging the 24 state-year values gives 15.12% denial and 5.01% interest, versus the correct 15.28% and 4.31%, because large states would weigh the same as small ones. |
| Straight lines with markers in charts | Annual data: smoothing draws values between years that do not exist, and step lines imply a value stays constant within a year. |
| Scope simplified to three questions | Keeps the project finishable. Typed fact/dimension tables and fairness analysis moved to the roadmap. |

## Issues and fixes

| Issue | Cause | Fix |
|---|---|---|
| Filter returned 0 rows | CSV read without `dtype=str`; codes were integers, rules were strings | Read with `dtype=str, keep_default_na=False`. When a filter returns nothing, print match counts and dtypes for each rule. |
| `IndexingError` on the 2025 filter | Copy-paste mistake: used 2024's `mask` on 2025's table | One function with local variables instead of copied code. |
| `ModuleNotFoundError: config` | `config` was saved as a notebook (`.ipynb`) and the import used the extension | Save as `config.py` in the notebook's folder; import without extension. |
| `NameError` / `IndentationError` | Function body pasted into cells outside the function | Keep the whole function in one cell. |
| `COUNT` and `SUM` gave different results | `CASE ... ELSE 0` returns 0 (not NULL) and `COUNT` counts zeros | Use `SUM(CASE ... THEN 1 ELSE 0 END)` or `COUNT(CASE ... THEN 1 END)`. |
| Wrong 2021 vs 2023 counts | Subquery counted the whole table instead of each state | Conditional aggregation inside the `GROUP BY`. |
| Average computed before filtering | Filter was applied to group averages, not to individual loans | Filter rows first, then aggregate. A count column showing 1 everywhere exposed it. |
| Percentages truncated to integers | Integer division in SQL Server | Multiply by `100.0`. |
| Loans above $10M and tiny decimals became `NULL` | Scientific notation is not parsed by `DECIMAL` | Parse through `FLOAT` first. |
| Blank text became 0 | `TRY_CAST('' AS DECIMAL)` returns 0 | `NULLIF(LTRIM(RTRIM(x)), '')` before casting. |
| Originated card showed 8,394,303 instead of 8,399,140 | The card was bound to `loan_count` (loans with a usable interest rate) instead of `originated_count` | Rebound to `originated_count`; caught by comparing with the SQL total. |
| DAX formula returned an error | The table appears in Power BI as `state_year_summary`, without the `vw_` prefix | Use the name shown in the Fields pane (autocomplete). |
| Wrong overall rates when dragging columns into cards | Average of ratios ignores volume | Measures that divide sums (see Decisions). |
| Chart lines looked misleading | Smooth lines invent in-between values; step lines imply constant values | Linear interpolation with markers. |
| View script failed when run as one batch | `CREATE VIEW` must be the first statement in a batch | `GO` before each view, and `CREATE OR ALTER`. |

## Validation checks performed

- 24 of 24 state-year row counts identical in Python and SQL; total 15,821,741.
- The eight decision counts add up to `record_count` (NJ 2024: 168,877).
- `denied_count` from two independent views matches in all 24 rows.
- Originated loans: 8,399,140 in the summary view; 8,394,303 used for the interest average; 4,837 excluded (0.06%).
- Spot checks: NJ 2024 denial rate 14.61% and average rate 6.58%; FL 2021 denial rate 16.60% on 1,004,308 decisions.
- Dashboard versus SQL, all states: 15,821,741 records, 8,399,140 originated loans, 15.28% denial rate, 4.31% weighted average rate.
- Dashboard versus SQL, New Jersey selected: 1,873,249 records, 1,002,990 originated loans, 13.86% denial rate, 4.07% weighted average rate. The slicer behaves the same on both pages.

## Open items

- [ ] Publish the repository to GitHub (add LinkedIn / email to the README author line first).
- [ ] Cosmetic: the small decorative trend charts inside some cards use state on their axis, so they show a single dot when one state is selected. Switch their axis to year or remove them.
- [ ] Apply the remaining quality rules in a typed fact table with lookup tables.
- [ ] Median interest rate as a robustness check.
- [ ] Denial reasons and loan type for Florida, to explore why its denial rate is highest and its recovery weakest.
- [ ] Lender concentration by state.
- [ ] Dashboard v2 (median rate, matrix of rates, drill-down by loan type).

## Appendix A: Processing log (24 files)

Also saved as `docs/data_processing_log.csv`.

| State | Year | Rows before | Rows after | % kept | Loaded in SQL | Diff |
|---|---|---:|---:|---:|---:|---:|
| FL | 2020 | 1,773,878 | 1,345,240 | 75.8 | 1,345,240 | 0 |
| FL | 2021 | 1,981,310 | 1,490,731 | 75.2 | 1,490,731 | 0 |
| FL | 2022 | 1,387,235 | 858,398 | 61.9 | 858,398 | 0 |
| FL | 2023 | 1,044,804 | 573,018 | 54.8 | 573,018 | 0 |
| FL | 2024 | 1,047,439 | 579,494 | 55.3 | 579,494 | 0 |
| FL | 2025 | 1,076,340 | 592,521 | 55.0 | 592,521 | 0 |
| NJ | 2020 | 677,121 | 531,780 | 78.5 | 531,780 | 0 |
| NJ | 2021 | 707,685 | 560,558 | 79.2 | 560,558 | 0 |
| NJ | 2022 | 414,459 | 263,683 | 63.6 | 263,683 | 0 |
| NJ | 2023 | 293,775 | 157,409 | 53.6 | 157,409 | 0 |
| NJ | 2024 | 323,940 | 168,877 | 52.1 | 168,877 | 0 |
| NJ | 2025 | 370,769 | 190,942 | 51.5 | 190,942 | 0 |
| OH | 2020 | 785,075 | 588,211 | 74.9 | 588,211 | 0 |
| OH | 2021 | 833,918 | 633,877 | 76.0 | 633,877 | 0 |
| OH | 2022 | 566,215 | 348,671 | 61.6 | 348,671 | 0 |
| OH | 2023 | 421,994 | 227,259 | 53.9 | 227,259 | 0 |
| OH | 2024 | 461,150 | 249,646 | 54.1 | 249,646 | 0 |
| OH | 2025 | 521,822 | 277,697 | 53.2 | 277,697 | 0 |
| TX | 2020 | 1,968,126 | 1,545,831 | 78.5 | 1,545,831 | 0 |
| TX | 2021 | 2,018,004 | 1,591,556 | 78.9 | 1,591,556 | 0 |
| TX | 2022 | 1,388,354 | 957,136 | 68.9 | 957,136 | 0 |
| TX | 2023 | 1,041,819 | 660,751 | 63.4 | 660,751 | 0 |
| TX | 2024 | 1,074,771 | 690,883 | 64.3 | 690,883 | 0 |
| TX | 2025 | 1,144,277 | 737,572 | 64.5 | 737,572 | 0 |
| **Total** | 2020-2025 | 23,324,280 | 15,821,741 | 67.8 | 15,821,741 | 0 |
