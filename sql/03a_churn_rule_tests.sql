-- =====================================================================
-- Step 3A: Churn rule tests (how the churn definition was chosen)
-- Test 1: "no own transactions for X months after a snapshot"
--         -> only 0.07%-0.12% churn (3-5 customers): too rare to use
-- Test 2: 5 "silent churn" rules, first half vs second half of 1998
--         -> chose R4 (money in OR balance dropped 50%+) = 4.46%, 200 customers
-- =====================================================================
USE berka;
GO

-- Makes the queries faster on 1 million rows (run once)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_trans_acct_date')
    CREATE INDEX ix_trans_acct_date ON stg.trans (account_id, trans_date)
    INCLUDE (is_bank_generated, amount, trans_type, balance_after);
GO

-- RESULT 1: customer activity per month (Jul 1997 - Dec 1998)
SELECT FORMAT(trans_date, 'yyyy-MM') AS month,
       COUNT(*)                   AS customer_transactions,
       COUNT(DISTINCT account_id) AS active_accounts
FROM stg.trans
WHERE is_bank_generated = 0
  AND trans_date >= '1997-07-01'
GROUP BY FORMAT(trans_date, 'yyyy-MM')
ORDER BY month;

-- RESULT 2: churn rate for 3 possible rules
WITH cust AS (
    SELECT account_id, trans_date FROM stg.trans WHERE is_bank_generated = 0
),
rules AS (
    SELECT CAST(snap AS DATE) AS snapshot_date, months AS outcome_months
    FROM (VALUES ('1998-01-01', 6), ('1998-07-01', 6), ('1998-10-01', 3)) v(snap, months)
)
SELECT r.snapshot_date,
       r.outcome_months,
       COUNT(*)     AS eligible_accounts,
       SUM(x.churn) AS churned,
       CAST(AVG(x.churn * 100.0) AS DECIMAL(5,2)) AS churn_rate_pct
FROM rules r
CROSS APPLY (
    SELECT a.account_id,
           CASE WHEN EXISTS (SELECT 1 FROM cust c
                             WHERE c.account_id = a.account_id
                               AND c.trans_date >= r.snapshot_date
                               AND c.trans_date <  DATEADD(MONTH, r.outcome_months, r.snapshot_date))
                THEN 0 ELSE 1 END AS churn
    FROM stg.account a
    WHERE a.open_date < DATEADD(MONTH, -6, r.snapshot_date)
      AND EXISTS (SELECT 1 FROM cust c
                  WHERE c.account_id = a.account_id
                    AND c.trans_date >= DATEADD(MONTH, -3, r.snapshot_date)
                    AND c.trans_date <  r.snapshot_date)
) x
GROUP BY r.snapshot_date, r.outcome_months
ORDER BY r.snapshot_date;
GO

-- ---------------------------------------------------------------------
-- TEST 2: silent churn rules R1-R5 (result: R1 1.29%, R2 3.68%, R3 1.31%, R4 4.46%, R5 0.60%)
-- ---------------------------------------------------------------------

WITH month_end AS (          -- last balance of each month per account
    SELECT account_id,
           trans_date,
           balance_after,
           ROW_NUMBER() OVER (PARTITION BY account_id, YEAR(trans_date), MONTH(trans_date)
                              ORDER BY trans_date DESC, trans_id DESC) AS rn
    FROM stg.trans
    WHERE trans_date >= '1998-01-01'
),
bal AS (                     -- average month-end balance: before vs after 1 July 1998
    SELECT account_id,
           AVG(CASE WHEN trans_date <  '1998-07-01' THEN balance_after END) AS bal_before,
           AVG(CASE WHEN trans_date >= '1998-07-01' THEN balance_after END) AS bal_after
    FROM month_end
    WHERE rn = 1
    GROUP BY account_id
),
act AS (                     -- customer activity and money in: before vs after
    SELECT account_id,
           SUM(CASE WHEN trans_date <  '1998-07-01' AND is_bank_generated = 0 THEN 1 ELSE 0 END) AS n_before,
           SUM(CASE WHEN trans_date >= '1998-07-01' AND is_bank_generated = 0 THEN 1 ELSE 0 END) AS n_after,
           SUM(CASE WHEN trans_date <  '1998-07-01' AND is_bank_generated = 0
                     AND trans_type = 'Credit' THEN amount ELSE 0 END) AS in_before,
           SUM(CASE WHEN trans_date >= '1998-07-01' AND is_bank_generated = 0
                     AND trans_type = 'Credit' THEN amount ELSE 0 END) AS in_after
    FROM stg.trans
    WHERE trans_date >= '1998-01-01'
    GROUP BY account_id
),
base AS (                    -- eligible: opened before 1998 and active in first half of 1998
    SELECT a.account_id,
           act.n_before, act.n_after, act.in_before, act.in_after,
           bal.bal_before, bal.bal_after
    FROM stg.account a
    JOIN act ON act.account_id = a.account_id
    JOIN bal ON bal.account_id = a.account_id
    WHERE a.open_date < '1998-01-01'
      AND act.n_before > 0
)
SELECT
    COUNT(*) AS eligible_accounts,
    CAST(AVG(CASE WHEN n_after <= 0.5 * n_before THEN 100.0 ELSE 0 END) AS DECIMAL(5,2)) AS R1_activity_drop_50,
    CAST(AVG(CASE WHEN in_before > 0 AND in_after <= 0.5 * in_before THEN 100.0 ELSE 0 END) AS DECIMAL(5,2)) AS R2_money_in_drop_50,
    CAST(AVG(CASE WHEN bal_before > 0 AND bal_after <= 0.5 * bal_before THEN 100.0 ELSE 0 END) AS DECIMAL(5,2)) AS R3_balance_drop_50,
    CAST(AVG(CASE WHEN (in_before > 0 AND in_after <= 0.5 * in_before)
                    OR (bal_before > 0 AND bal_after <= 0.5 * bal_before) THEN 100.0 ELSE 0 END) AS DECIMAL(5,2)) AS R4_money_in_or_balance,
    CAST(AVG(CASE WHEN bal_before > 0 AND bal_after <= 0.3 * bal_before THEN 100.0 ELSE 0 END) AS DECIMAL(5,2)) AS R5_balance_drop_70
FROM base;