-- 1) Create the database (run this block alone)
CREATE DATABASE HMDA;
GO

-- SIMPLE recovery keeps the transaction log small during big loads
ALTER DATABASE HMDA SET RECOVERY SIMPLE;
GO

USE HMDA;
GO

-- 2) Staging table: every column as text, same order as the clean CSV files.
--    Hyphens in the original names are replaced with underscores.
--    BULK INSERT matches columns by POSITION, not by name.
CREATE TABLE dbo.stg_hmda (
    activity_year                        VARCHAR(100) NULL,
    lei                                  VARCHAR(100) NULL,
    derived_msa_md                       VARCHAR(100) NULL,
    state_code                           VARCHAR(100) NULL,
    county_code                          VARCHAR(100) NULL,
    census_tract                         VARCHAR(100) NULL,
    conforming_loan_limit                VARCHAR(100) NULL,
    derived_loan_product_type            VARCHAR(100) NULL,
    derived_ethnicity                    VARCHAR(100) NULL,
    derived_race                         VARCHAR(100) NULL,
    derived_sex                          VARCHAR(100) NULL,
    action_taken                         VARCHAR(100) NULL,
    purchaser_type                       VARCHAR(100) NULL,
    preapproval                          VARCHAR(100) NULL,
    loan_type                            VARCHAR(100) NULL,
    loan_purpose                         VARCHAR(100) NULL,
    loan_amount                          VARCHAR(100) NULL,
    loan_to_value_ratio                  VARCHAR(100) NULL,
    interest_rate                        VARCHAR(100) NULL,
    rate_spread                          VARCHAR(100) NULL,
    hoepa_status                         VARCHAR(100) NULL,
    total_loan_costs                     VARCHAR(100) NULL,
    origination_charges                  VARCHAR(100) NULL,
    discount_points                      VARCHAR(100) NULL,
    lender_credits                       VARCHAR(100) NULL,
    loan_term                            VARCHAR(100) NULL,
    prepayment_penalty_term              VARCHAR(100) NULL,
    intro_rate_period                    VARCHAR(100) NULL,
    negative_amortization                VARCHAR(100) NULL,
    interest_only_payment                VARCHAR(100) NULL,
    balloon_payment                      VARCHAR(100) NULL,
    other_nonamortizing_features         VARCHAR(100) NULL,
    property_value                       VARCHAR(100) NULL,
    total_units                          VARCHAR(100) NULL,
    income                               VARCHAR(100) NULL,
    debt_to_income_ratio                 VARCHAR(100) NULL,
    applicant_credit_score_type          VARCHAR(100) NULL,
    co_applicant_credit_score_type       VARCHAR(100) NULL,
    applicant_ethnicity_1                VARCHAR(100) NULL,
    applicant_race_1                     VARCHAR(100) NULL,
    applicant_sex                        VARCHAR(100) NULL,
    co_applicant_sex                     VARCHAR(100) NULL,
    applicant_age                        VARCHAR(100) NULL,
    co_applicant_age                     VARCHAR(100) NULL,
    submission_of_application            VARCHAR(100) NULL,
    initially_payable_to_institution     VARCHAR(100) NULL,
    aus_1                                VARCHAR(100) NULL,
    aus_2                                VARCHAR(100) NULL,
    denial_reason_1                      VARCHAR(100) NULL,
    tract_minority_population_percent    VARCHAR(100) NULL,
    ffiec_msa_md_median_family_income    VARCHAR(100) NULL,
    tract_to_msa_income_percentage       VARCHAR(100) NULL,
    tract_owner_occupied_units           VARCHAR(100) NULL,
    tract_one_to_four_family_homes       VARCHAR(100) NULL,
    tract_median_age_of_housing_units    VARCHAR(100) NULL
);
GO

-- 3) Test load: one file only (NJ 2024). Change the path to your real one.
--    The SQL Server service account must be able to read this folder.
BULK INSERT dbo.stg_hmda
FROM 'D:\JupyterNotebook\HMDA\clean\nj_2024_clean.csv'
WITH (
    FORMAT          = 'CSV',
    FIRSTROW        = 2,          -- skip the header row
    FIELDQUOTE      = '"',
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '\n',       -- files written by pandas on Windows end lines with CRLF
    TABLOCK
);
GO

-- 4) Checks. Expected for NJ 2024: 168,877 rows
SELECT COUNT(*) AS total_rows FROM dbo.stg_hmda;

SELECT activity_year, state_code, COUNT(*) AS n
FROM dbo.stg_hmda
GROUP BY activity_year, state_code;

SELECT TOP 5 * FROM dbo.stg_hmda;


-- (Optional but recommended on a 16 GB laptop) cap SQL Server memory at 8 GB
-- so Windows and Jupyter keep some RAM. Skip it if you prefer.
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'max server memory (MB)', 8192;
RECONFIGURE;
GO

-- 1) Start from an empty staging table.
--    (It still holds the NJ 2024 test load, so we clear it to avoid duplicates.
--     This also makes the script safe to re-run after any failure.)
TRUNCATE TABLE dbo.stg_hmda;
GO

-- 2) Loop over the 24 files: 4 states x 6 years
DECLARE @folder NVARCHAR(400) = N'D:\JupyterNotebook\HMDA\clean\';   -- must end with a backslash

DECLARE @states TABLE (st CHAR(2));
INSERT INTO @states VALUES ('NJ'), ('OH'), ('FL'), ('TX');

DECLARE @years TABLE (yr INT);
INSERT INTO @years VALUES (2020), (2021), (2022), (2023), (2024), (2025);

DECLARE @st CHAR(2), @yr INT, @file NVARCHAR(500), @sql NVARCHAR(MAX), @msg NVARCHAR(600);

DECLARE file_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.st, y.yr
    FROM @states AS s
    CROSS JOIN @years AS y
    ORDER BY s.st, y.yr;

OPEN file_cursor;
FETCH NEXT FROM file_cursor INTO @st, @yr;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @file = @folder + LOWER(@st) + N'_' + CAST(@yr AS NVARCHAR(4)) + N'_clean.csv';

    -- BULK INSERT needs the file name as a literal, so we build the command as text
    SET @sql = N'BULK INSERT dbo.stg_hmda FROM ''' + @file + N''' WITH ('
             + N'FORMAT = ''CSV'', FIRSTROW = 2, FIELDQUOTE = ''"'', '
             + N'FIELDTERMINATOR = '','', ROWTERMINATOR = ''\n'', TABLOCK);';

    SET @msg = CONVERT(NVARCHAR(19), GETDATE(), 120) + N'  loading  ' + @file;
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;        -- shows progress immediately

    EXEC sp_executesql @sql;

    FETCH NEXT FROM file_cursor INTO @st, @yr;
END

CLOSE file_cursor;
DEALLOCATE file_cursor;

SET @msg = CONVERT(NVARCHAR(19), GETDATE(), 120) + N'  done';
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
GO

-- 3) Reconciliation: actual rows in SQL vs the "rows_after" column of the Python report
;WITH expected (state_code, activity_year, expected_rows) AS (
    SELECT * FROM (VALUES
        ('FL','2020',1345240), ('FL','2021',1490731), ('FL','2022', 858398),
        ('FL','2023', 573018), ('FL','2024', 579494), ('FL','2025', 592521),
        ('NJ','2020', 531780), ('NJ','2021', 560558), ('NJ','2022', 263683),
        ('NJ','2023', 157409), ('NJ','2024', 168877), ('NJ','2025', 190942),
        ('OH','2020', 588211), ('OH','2021', 633877), ('OH','2022', 348671),
        ('OH','2023', 227259), ('OH','2024', 249646), ('OH','2025', 277697),
        ('TX','2020',1545831), ('TX','2021',1591556), ('TX','2022', 957136),
        ('TX','2023', 660751), ('TX','2024', 690883), ('TX','2025', 737572)
    ) AS v (state_code, activity_year, expected_rows)
),
actual AS (
    SELECT state_code, activity_year, COUNT(*) AS actual_rows
    FROM dbo.stg_hmda
    GROUP BY state_code, activity_year
)
SELECT e.state_code, e.activity_year, e.expected_rows, a.actual_rows,
       a.actual_rows - e.expected_rows AS diff
FROM expected AS e
LEFT JOIN actual AS a
       ON a.state_code = e.state_code AND a.activity_year = e.activity_year
ORDER BY e.state_code, e.activity_year;

-- Expected grand total: 15,821,741
SELECT COUNT_BIG(*) AS total_rows FROM dbo.stg_hmda;
GO

SELECT * FROM (
    SELECT TOP (30) 'loan_amount' AS col_name, loan_amount AS val, COUNT_BIG(*) AS n
    FROM dbo.stg_hmda
    WHERE LTRIM(RTRIM(loan_amount)) <> '' AND loan_amount NOT IN ('NA','Exempt')
      AND TRY_CAST(loan_amount AS DECIMAL(18,4)) IS NULL
    GROUP BY loan_amount
    ORDER BY COUNT_BIG(*) DESC
) AS t_loan_amount
UNION ALL
SELECT * FROM (
    SELECT TOP (30) 'rate_spread' AS col_name, rate_spread AS val, COUNT_BIG(*) AS n
    FROM dbo.stg_hmda
    WHERE LTRIM(RTRIM(rate_spread)) <> '' AND rate_spread NOT IN ('NA','Exempt')
      AND TRY_CAST(rate_spread AS DECIMAL(18,4)) IS NULL
    GROUP BY rate_spread
    ORDER BY COUNT_BIG(*) DESC
) AS t_rate_spread
UNION ALL
SELECT * FROM (
    SELECT TOP (30) 'loan_to_value_ratio' AS col_name, loan_to_value_ratio AS val, COUNT_BIG(*) AS n
    FROM dbo.stg_hmda
    WHERE LTRIM(RTRIM(loan_to_value_ratio)) <> '' AND loan_to_value_ratio NOT IN ('NA','Exempt')
      AND TRY_CAST(loan_to_value_ratio AS DECIMAL(18,4)) IS NULL
    GROUP BY loan_to_value_ratio
    ORDER BY COUNT_BIG(*) DESC
) AS t_loan_to_value_ratio
UNION ALL
SELECT * FROM (
    SELECT TOP (30) 'discount_points' AS col_name, discount_points AS val, COUNT_BIG(*) AS n
    FROM dbo.stg_hmda
    WHERE LTRIM(RTRIM(discount_points)) <> '' AND discount_points NOT IN ('NA','Exempt')
      AND TRY_CAST(discount_points AS DECIMAL(18,4)) IS NULL
    GROUP BY discount_points
    ORDER BY COUNT_BIG(*) DESC
) AS t_discount_points
ORDER BY col_name, n DESC;
GO

-- B) Ranges of the numeric columns after turning blank / 'NA' / 'Exempt' into NULL.
--    NOTE: TRY_CAST('' AS DECIMAL) returns 0 in SQL Server, which is why blanks
--    are turned into NULL with NULLIF first. Remember this when we build the fact table.
SELECT v.col_name,
       COUNT_BIG(v.num)                                  AS n_valid,
       MIN(v.num)                                        AS min_val,
       MAX(v.num)                                        AS max_val,
       SUM(CASE WHEN v.num < 0 THEN 1 ELSE 0 END)        AS n_negative,
       SUM(CASE WHEN v.num = 0 THEN 1 ELSE 0 END)        AS n_zero
FROM dbo.stg_hmda AS s
CROSS APPLY (VALUES
        ('loan_amount', TRY_CAST(NULLIF(LTRIM(RTRIM(loan_amount)), '') AS DECIMAL(18,4))),
        ('loan_to_value_ratio', TRY_CAST(NULLIF(LTRIM(RTRIM(loan_to_value_ratio)), '') AS DECIMAL(18,4))),
        ('interest_rate', TRY_CAST(NULLIF(LTRIM(RTRIM(interest_rate)), '') AS DECIMAL(18,4))),
        ('rate_spread', TRY_CAST(NULLIF(LTRIM(RTRIM(rate_spread)), '') AS DECIMAL(18,4))),
        ('total_loan_costs', TRY_CAST(NULLIF(LTRIM(RTRIM(total_loan_costs)), '') AS DECIMAL(18,4))),
        ('origination_charges', TRY_CAST(NULLIF(LTRIM(RTRIM(origination_charges)), '') AS DECIMAL(18,4))),
        ('discount_points', TRY_CAST(NULLIF(LTRIM(RTRIM(discount_points)), '') AS DECIMAL(18,4))),
        ('lender_credits', TRY_CAST(NULLIF(LTRIM(RTRIM(lender_credits)), '') AS DECIMAL(18,4))),
        ('loan_term', TRY_CAST(NULLIF(LTRIM(RTRIM(loan_term)), '') AS DECIMAL(18,4))),
        ('property_value', TRY_CAST(NULLIF(LTRIM(RTRIM(property_value)), '') AS DECIMAL(18,4))),
        ('income', TRY_CAST(NULLIF(LTRIM(RTRIM(income)), '') AS DECIMAL(18,4))),
        ('tract_minority_population_percent', TRY_CAST(NULLIF(LTRIM(RTRIM(tract_minority_population_percent)), '') AS DECIMAL(18,4))),
        ('ffiec_msa_md_median_family_income', TRY_CAST(NULLIF(LTRIM(RTRIM(ffiec_msa_md_median_family_income)), '') AS DECIMAL(18,4))),
        ('tract_to_msa_income_percentage', TRY_CAST(NULLIF(LTRIM(RTRIM(tract_to_msa_income_percentage)), '') AS DECIMAL(18,4))),
        ('tract_owner_occupied_units', TRY_CAST(NULLIF(LTRIM(RTRIM(tract_owner_occupied_units)), '') AS DECIMAL(18,4))),
        ('tract_one_to_four_family_homes', TRY_CAST(NULLIF(LTRIM(RTRIM(tract_one_to_four_family_homes)), '') AS DECIMAL(18,4))),
        ('tract_median_age_of_housing_units', TRY_CAST(NULLIF(LTRIM(RTRIM(tract_median_age_of_housing_units)), '') AS DECIMAL(18,4)))
) AS v (col_name, num)
GROUP BY v.col_name
ORDER BY v.col_name;
GO

-- C1) Which actions come with a denial reason?  (10 = not applicable, 1111 = exempt)
SELECT action_taken,
       COUNT_BIG(*)                                                              AS n,
       SUM(CASE WHEN denial_reason_1 IN ('1','2','3','4','5','6','7','8','9') THEN 1 ELSE 0 END) AS with_reason,
       SUM(CASE WHEN denial_reason_1 = '10'   THEN 1 ELSE 0 END)                 AS reason_not_applicable,
       SUM(CASE WHEN denial_reason_1 = '1111' THEN 1 ELSE 0 END)                 AS reason_exempt
FROM dbo.stg_hmda
GROUP BY action_taken
ORDER BY action_taken;
GO

-- C2) For which actions is an interest rate present?
SELECT action_taken,
       COUNT_BIG(*) AS n,
       SUM(CASE WHEN TRY_CAST(NULLIF(LTRIM(RTRIM(interest_rate)), '') AS DECIMAL(18,4)) IS NOT NULL
                THEN 1 ELSE 0 END) AS rate_present
FROM dbo.stg_hmda
GROUP BY action_taken
ORDER BY action_taken;
GO

-- C3) Do co_applicant_sex and co_applicant_age agree about "no co-applicant"?
--     (sex 5 = no co-applicant, age 9999 = no co-applicant)
SELECT co_applicant_sex, co_applicant_age, COUNT_BIG(*) AS n
FROM dbo.stg_hmda
WHERE (co_applicant_sex = '5' AND co_applicant_age <> '9999')
   OR (co_applicant_sex <> '5' AND co_applicant_age = '9999')
GROUP BY co_applicant_sex, co_applicant_age
ORDER BY n DESC;
GO

SELECT v.rule_name, SUM(v.hit) AS rows_hit
FROM dbo.stg_hmda AS s
CROSS APPLY (SELECT
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.loan_amount)), '') AS FLOAT) AS loan_amount_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.loan_to_value_ratio)), '') AS FLOAT) AS loan_to_value_ratio_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.interest_rate)), '') AS FLOAT) AS interest_rate_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.rate_spread)), '') AS FLOAT) AS rate_spread_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.total_loan_costs)), '') AS FLOAT) AS total_loan_costs_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.origination_charges)), '') AS FLOAT) AS origination_charges_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.discount_points)), '') AS FLOAT) AS discount_points_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.lender_credits)), '') AS FLOAT) AS lender_credits_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.loan_term)), '') AS FLOAT) AS loan_term_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.property_value)), '') AS FLOAT) AS property_value_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.income)), '') AS FLOAT) AS income_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.tract_minority_population_percent)), '') AS FLOAT) AS tract_minority_population_percent_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.ffiec_msa_md_median_family_income)), '') AS FLOAT) AS ffiec_msa_md_median_family_income_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.tract_to_msa_income_percentage)), '') AS FLOAT) AS tract_to_msa_income_percentage_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.tract_owner_occupied_units)), '') AS FLOAT) AS tract_owner_occupied_units_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.tract_one_to_four_family_homes)), '') AS FLOAT) AS tract_one_to_four_family_homes_f,
    TRY_CAST(NULLIF(LTRIM(RTRIM(s.tract_median_age_of_housing_units)), '') AS FLOAT) AS tract_median_age_of_housing_units_f
) AS n
CROSS APPLY (VALUES
    -- Part 1: is every numeric-looking value readable once we use FLOAT? (expect 0 everywhere)
    ('FLOAT conversion still fails: loan_amount', CASE WHEN LTRIM(RTRIM(s.loan_amount)) <> '' AND s.loan_amount NOT IN ('NA','Exempt') AND n.loan_amount_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: loan_to_value_ratio', CASE WHEN LTRIM(RTRIM(s.loan_to_value_ratio)) <> '' AND s.loan_to_value_ratio NOT IN ('NA','Exempt') AND n.loan_to_value_ratio_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: interest_rate', CASE WHEN LTRIM(RTRIM(s.interest_rate)) <> '' AND s.interest_rate NOT IN ('NA','Exempt') AND n.interest_rate_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: rate_spread', CASE WHEN LTRIM(RTRIM(s.rate_spread)) <> '' AND s.rate_spread NOT IN ('NA','Exempt') AND n.rate_spread_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: total_loan_costs', CASE WHEN LTRIM(RTRIM(s.total_loan_costs)) <> '' AND s.total_loan_costs NOT IN ('NA','Exempt') AND n.total_loan_costs_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: origination_charges', CASE WHEN LTRIM(RTRIM(s.origination_charges)) <> '' AND s.origination_charges NOT IN ('NA','Exempt') AND n.origination_charges_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: discount_points', CASE WHEN LTRIM(RTRIM(s.discount_points)) <> '' AND s.discount_points NOT IN ('NA','Exempt') AND n.discount_points_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: lender_credits', CASE WHEN LTRIM(RTRIM(s.lender_credits)) <> '' AND s.lender_credits NOT IN ('NA','Exempt') AND n.lender_credits_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: loan_term', CASE WHEN LTRIM(RTRIM(s.loan_term)) <> '' AND s.loan_term NOT IN ('NA','Exempt') AND n.loan_term_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: property_value', CASE WHEN LTRIM(RTRIM(s.property_value)) <> '' AND s.property_value NOT IN ('NA','Exempt') AND n.property_value_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: income', CASE WHEN LTRIM(RTRIM(s.income)) <> '' AND s.income NOT IN ('NA','Exempt') AND n.income_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: tract_minority_population_percent', CASE WHEN LTRIM(RTRIM(s.tract_minority_population_percent)) <> '' AND s.tract_minority_population_percent NOT IN ('NA','Exempt') AND n.tract_minority_population_percent_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: ffiec_msa_md_median_family_income', CASE WHEN LTRIM(RTRIM(s.ffiec_msa_md_median_family_income)) <> '' AND s.ffiec_msa_md_median_family_income NOT IN ('NA','Exempt') AND n.ffiec_msa_md_median_family_income_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: tract_to_msa_income_percentage', CASE WHEN LTRIM(RTRIM(s.tract_to_msa_income_percentage)) <> '' AND s.tract_to_msa_income_percentage NOT IN ('NA','Exempt') AND n.tract_to_msa_income_percentage_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: tract_owner_occupied_units', CASE WHEN LTRIM(RTRIM(s.tract_owner_occupied_units)) <> '' AND s.tract_owner_occupied_units NOT IN ('NA','Exempt') AND n.tract_owner_occupied_units_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: tract_one_to_four_family_homes', CASE WHEN LTRIM(RTRIM(s.tract_one_to_four_family_homes)) <> '' AND s.tract_one_to_four_family_homes NOT IN ('NA','Exempt') AND n.tract_one_to_four_family_homes_f IS NULL THEN 1 ELSE 0 END),
    ('FLOAT conversion still fails: tract_median_age_of_housing_units', CASE WHEN LTRIM(RTRIM(s.tract_median_age_of_housing_units)) <> '' AND s.tract_median_age_of_housing_units NOT IN ('NA','Exempt') AND n.tract_median_age_of_housing_units_f IS NULL THEN 1 ELSE 0 END),
    -- Part 2: proposed range rules (values outside the range would become NULL in the fact table)
    ('loan_amount > 5,000,000', CASE WHEN n.loan_amount_f > 5000000 THEN 1 ELSE 0 END),
    ('loan_amount > 10,000,000', CASE WHEN n.loan_amount_f > 10000000 THEN 1 ELSE 0 END),
    ('income <= 0 (thousands of $)', CASE WHEN n.income_f <= 0 THEN 1 ELSE 0 END),
    ('income > 10,000 (= over $10M)', CASE WHEN n.income_f > 10000 THEN 1 ELSE 0 END),
    ('interest_rate <= 0', CASE WHEN n.interest_rate_f <= 0 THEN 1 ELSE 0 END),
    ('interest_rate > 15', CASE WHEN n.interest_rate_f > 15 THEN 1 ELSE 0 END),
    ('interest_rate > 20', CASE WHEN n.interest_rate_f > 20 THEN 1 ELSE 0 END),
    ('rate_spread < -10', CASE WHEN n.rate_spread_f < -10 THEN 1 ELSE 0 END),
    ('rate_spread > 20', CASE WHEN n.rate_spread_f > 20 THEN 1 ELSE 0 END),
    ('loan_term < 12 months', CASE WHEN n.loan_term_f < 12 THEN 1 ELSE 0 END),
    ('loan_term > 480 months', CASE WHEN n.loan_term_f > 480 THEN 1 ELSE 0 END),
    ('loan_to_value_ratio <= 0', CASE WHEN n.loan_to_value_ratio_f <= 0 THEN 1 ELSE 0 END),
    ('loan_to_value_ratio > 200', CASE WHEN n.loan_to_value_ratio_f > 200 THEN 1 ELSE 0 END),
    ('property_value = 2147483647 (INT max)', CASE WHEN n.property_value_f = 2147483647 THEN 1 ELSE 0 END),
    ('property_value > 100,000,000', CASE WHEN n.property_value_f > 100000000 THEN 1 ELSE 0 END),
    ('property_value < 10,000', CASE WHEN n.property_value_f < 10000 THEN 1 ELSE 0 END),
    ('total_loan_costs > 25% of loan', CASE WHEN n.total_loan_costs_f > 0.25 * n.loan_amount_f THEN 1 ELSE 0 END),
    ('origination_charges > 25% of loan', CASE WHEN n.origination_charges_f > 0.25 * n.loan_amount_f THEN 1 ELSE 0 END),
    ('discount_points > 25% of loan', CASE WHEN n.discount_points_f > 0.25 * n.loan_amount_f THEN 1 ELSE 0 END),
    ('lender_credits > 25% of loan', CASE WHEN n.lender_credits_f > 0.25 * n.loan_amount_f THEN 1 ELSE 0 END),
    ('ffiec_msa_md_median_family_income = 0', CASE WHEN n.ffiec_msa_md_median_family_income_f = 0 THEN 1 ELSE 0 END),
    ('tract_to_msa_income_percentage = 0', CASE WHEN n.tract_to_msa_income_percentage_f = 0 THEN 1 ELSE 0 END),
    ('tract_median_age_of_housing_units = 0', CASE WHEN n.tract_median_age_of_housing_units_f = 0 THEN 1 ELSE 0 END),
    ('tract_owner_occupied_units = 0 AND tract_one_to_four_family_homes = 0', CASE WHEN n.tract_owner_occupied_units_f = 0 AND n.tract_one_to_four_family_homes_f = 0 THEN 1 ELSE 0 END)
) AS v (rule_name, hit)
GROUP BY v.rule_name
ORDER BY v.rule_name;
GO