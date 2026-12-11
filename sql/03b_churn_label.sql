-- =====================================================================
-- Step 3B: Final churn label (table: mart.churn_label)
-- Snapshot = 1 July 1998. Compare Jan-Jun 1998 vs Jul-Dec 1998.
-- Churn = money coming in OR average month-end balance dropped by 50%+
-- Eligible = account opened before 1998 and active in Jan-Jun 1998
-- Result: 4,487 customers, 200 churned (4.46%)
-- =====================================================================
USE berka;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'mart') EXEC('CREATE SCHEMA mart');
GO

DROP TABLE IF EXISTS mart.churn_label;

WITH month_end AS (
    SELECT account_id, trans_date, balance_after,
           ROW_NUMBER() OVER (PARTITION BY account_id, YEAR(trans_date), MONTH(trans_date)
                              ORDER BY trans_date DESC, trans_id DESC) AS rn
    FROM stg.trans
    WHERE trans_date >= '1998-01-01'
),
bal AS (
    SELECT account_id,
           AVG(CASE WHEN trans_date <  '1998-07-01' THEN balance_after END) AS bal_before,
           AVG(CASE WHEN trans_date >= '1998-07-01' THEN balance_after END) AS bal_after
    FROM month_end
    WHERE rn = 1
    GROUP BY account_id
),
act AS (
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
base AS (
    SELECT a.account_id,
           act.n_before, act.n_after, act.in_before, act.in_after,
           bal.bal_before, bal.bal_after,
           CASE WHEN act.in_before > 0 AND act.in_after <= 0.5 * act.in_before THEN 1 ELSE 0 END AS money_in_dropped,
           CASE WHEN bal.bal_before > 0 AND bal.bal_after <= 0.5 * bal.bal_before THEN 1 ELSE 0 END AS balance_dropped
    FROM stg.account a
    JOIN act ON act.account_id = a.account_id
    JOIN bal ON bal.account_id = a.account_id
    WHERE a.open_date < '1998-01-01'
      AND act.n_before > 0
)
SELECT
    account_id,
    CAST('1998-07-01' AS DATE) AS snapshot_date,
    n_before, n_after,
    in_before, in_after,
    CAST(bal_before AS DECIMAL(18,2)) AS bal_before,
    CAST(bal_after  AS DECIMAL(18,2)) AS bal_after,
    CASE WHEN money_in_dropped = 1 OR balance_dropped = 1 THEN 1 ELSE 0 END AS churn,
    CASE WHEN money_in_dropped = 1 AND balance_dropped = 1 THEN 'Money in and balance dropped'
         WHEN money_in_dropped = 1 THEN 'Money in dropped'
         WHEN balance_dropped  = 1 THEN 'Balance dropped'
         ELSE 'Stayed' END AS churn_reason
INTO mart.churn_label
FROM base;
GO

ALTER TABLE mart.churn_label ALTER COLUMN account_id INT NOT NULL;
GO
ALTER TABLE mart.churn_label ADD CONSTRAINT pk_churn_label PRIMARY KEY (account_id);
GO

-- CHECK 1: total customers, churners, churn rate (result: 4487, 200, 4.46%)
SELECT COUNT(*) AS customers,
       SUM(churn) AS churned,
       CAST(AVG(churn * 100.0) AS DECIMAL(5,2)) AS churn_rate_pct
FROM mart.churn_label;

-- CHECK 2: why customers were marked as churned
-- (result: Stayed 4287, Money in dropped 141, Balance dropped 35, Both 24)
SELECT churn_reason, COUNT(*) AS customers
FROM mart.churn_label
GROUP BY churn_reason
ORDER BY customers DESC;
