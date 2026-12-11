USE berka;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg') EXEC('CREATE SCHEMA stg');
GO

-- 1. ACCOUNT
DROP TABLE IF EXISTS stg.account;
SELECT
    CAST(account_id AS INT)  AS account_id,
    CAST(district_id AS INT) AS district_id,
    CASE frequency
        WHEN 'POPLATEK MESICNE'   THEN 'Monthly'
        WHEN 'POPLATEK TYDNE'     THEN 'Weekly'
        WHEN 'POPLATEK PO OBRATU' THEN 'After transaction'
        ELSE frequency END   AS statement_frequency,
    CONVERT(DATE, '19' + [date], 112) AS open_date
INTO stg.account
FROM raw.account;

-- 2. CLIENT (women have +50 added to the birth month)
DROP TABLE IF EXISTS stg.client;
WITH c AS (
    SELECT CAST(client_id AS INT)   AS client_id,
           CAST(district_id AS INT) AS district_id,
           birth_number,
           CAST(SUBSTRING(birth_number, 3, 2) AS INT) AS mm
    FROM raw.client
)
SELECT
    client_id,
    district_id,
    CASE WHEN mm > 50 THEN 'Female' ELSE 'Male' END AS gender,
    DATEFROMPARTS(1900 + CAST(LEFT(birth_number, 2) AS INT),
                  CASE WHEN mm > 50 THEN mm - 50 ELSE mm END,
                  CAST(RIGHT(birth_number, 2) AS INT)) AS birth_date
INTO stg.client
FROM c;

-- 3. DISPOSITION (who is linked to which account)
DROP TABLE IF EXISTS stg.disp;
SELECT
    CAST(disp_id AS INT)    AS disp_id,
    CAST(client_id AS INT)  AS client_id,
    CAST(account_id AS INT) AS account_id,
    CASE [type] WHEN 'OWNER' THEN 'Owner' WHEN 'DISPONENT' THEN 'User' ELSE [type] END AS role
INTO stg.disp
FROM raw.disp;

-- 4. PERMANENT ORDERS
DROP TABLE IF EXISTS stg.orders;
SELECT
    CAST(order_id AS INT)   AS order_id,
    CAST(account_id AS INT) AS account_id,
    bank_to,
    account_to,
    TRY_CAST(amount AS DECIMAL(18,2)) AS amount,
    CASE LTRIM(RTRIM(k_symbol))
        WHEN 'POJISTNE' THEN 'Insurance'
        WHEN 'SIPO'     THEN 'Household'
        WHEN 'LEASING'  THEN 'Leasing'
        WHEN 'UVER'     THEN 'Loan payment'
        ELSE 'Other' END AS order_purpose
INTO stg.orders
FROM raw.orders;

-- 5. TRANSACTIONS
DROP TABLE IF EXISTS stg.trans;
SELECT
    CAST(trans_id AS INT)   AS trans_id,
    CAST(account_id AS INT) AS account_id,
    CONVERT(DATE, '19' + [date], 112) AS trans_date,
    CASE [type]
        WHEN 'PRIJEM' THEN 'Credit'
        WHEN 'VYDAJ'  THEN 'Withdrawal'
        WHEN 'VYBER'  THEN 'Withdrawal'
        ELSE [type] END AS trans_type,
    CASE LTRIM(RTRIM(operation))
        WHEN 'VYBER KARTOU'   THEN 'Card withdrawal'
        WHEN 'VKLAD'          THEN 'Cash deposit'
        WHEN 'PREVOD Z UCTU'  THEN 'Transfer in'
        WHEN 'VYBER'          THEN 'Cash withdrawal'
        WHEN 'PREVOD NA UCET' THEN 'Transfer out'
        WHEN ''               THEN NULL
        ELSE operation END AS operation,
    TRY_CAST(amount  AS DECIMAL(18,2)) AS amount,
    TRY_CAST(balance AS DECIMAL(18,2)) AS balance_after,
    CASE LTRIM(RTRIM(k_symbol))
        WHEN 'POJISTNE'    THEN 'Insurance'
        WHEN 'SLUZBY'      THEN 'Statement fee'
        WHEN 'UROK'        THEN 'Interest credited'
        WHEN 'SANKC. UROK' THEN 'Sanction interest'
        WHEN 'SIPO'        THEN 'Household'
        WHEN 'DUCHOD'      THEN 'Pension'
        WHEN 'UVER'        THEN 'Loan payment'
        ELSE NULL END AS purpose,
    CASE WHEN LTRIM(RTRIM(k_symbol)) IN ('UROK', 'SANKC. UROK', 'SLUZBY')
         THEN 1 ELSE 0 END AS is_bank_generated,
    NULLIF(LTRIM(RTRIM(bank)), '')    AS partner_bank,
    NULLIF(LTRIM(RTRIM(account)), '') AS partner_account
INTO stg.trans
FROM raw.trans;

-- 6. LOAN
DROP TABLE IF EXISTS stg.loan;
SELECT
    CAST(loan_id AS INT)    AS loan_id,
    CAST(account_id AS INT) AS account_id,
    CONVERT(DATE, '19' + [date], 112) AS loan_date,
    TRY_CAST(amount   AS DECIMAL(18,2)) AS amount,
    CAST(duration AS INT)               AS duration_months,
    TRY_CAST(payments AS DECIMAL(18,2)) AS monthly_payment,
    status,
    CASE status
        WHEN 'A' THEN 'Finished - OK'
        WHEN 'B' THEN 'Finished - not paid'
        WHEN 'C' THEN 'Running - OK'
        WHEN 'D' THEN 'Running - in debt'
    END AS status_desc,
    CASE WHEN status IN ('B', 'D') THEN 1 ELSE 0 END AS is_bad_loan
INTO stg.loan
FROM raw.loan;

-- 7. CARD
DROP TABLE IF EXISTS stg.card;
SELECT
    CAST(card_id AS INT) AS card_id,
    CAST(disp_id AS INT) AS disp_id,
    [type] AS card_type,
    CONVERT(DATE, '19' + LEFT(issued, 6), 112) AS issued_date
INTO stg.card
FROM raw.card;

-- 8. DISTRICT ('?' values become NULL)
DROP TABLE IF EXISTS stg.district;
SELECT
    CAST(a1 AS INT) AS district_id,
    a2 AS district_name,
    a3 AS region,
    TRY_CAST(a4  AS INT)          AS population,
    TRY_CAST(a9  AS INT)          AS num_cities,
    TRY_CAST(a10 AS DECIMAL(5,1)) AS urban_ratio,
    TRY_CAST(a11 AS INT)          AS avg_salary,
    TRY_CAST(a12 AS DECIMAL(5,2)) AS unemployment_95,
    TRY_CAST(a13 AS DECIMAL(5,2)) AS unemployment_96,
    TRY_CAST(a14 AS INT)          AS entrepreneurs_per_1000,
    TRY_CAST(a15 AS INT)          AS crimes_95,
    TRY_CAST(a16 AS INT)          AS crimes_96
INTO stg.district
FROM raw.district;
GO

-- ===== CHECKS (send me a screenshot of these) =====
-- A. Every code translated? No Czech words should appear
SELECT trans_type, COUNT(*) AS n FROM stg.trans GROUP BY trans_type;
SELECT operation,  COUNT(*) AS n FROM stg.trans GROUP BY operation ORDER BY n DESC;
SELECT purpose,    COUNT(*) AS n FROM stg.trans GROUP BY purpose   ORDER BY n DESC;

-- B. Gender split and age range
SELECT gender, COUNT(*) AS n, MIN(birth_date) AS oldest, MAX(birth_date) AS youngest
FROM stg.client GROUP BY gender;

-- C. Loans by status
SELECT status_desc, COUNT(*) AS n FROM stg.loan GROUP BY status_desc;