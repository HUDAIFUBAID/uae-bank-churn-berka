-- =====================================================================
-- Step 4: Feature mart (table: mart.account_features)
-- One row per customer (4,487) with ~35 behaviour features + churn label.
-- GOLDEN RULE: every feature uses ONLY data before the snapshot (1 July 1998).
-- Not used (leakage): loan status (recorded at end of 1998).
-- Note: standing orders have no date in the source data, used as-is.
-- =====================================================================
USE berka;
GO

DROP TABLE IF EXISTS mart.account_features;
GO

DECLARE @snap DATE = '1998-07-01';

WITH pop AS (
    SELECT account_id, churn FROM mart.churn_label
),
owner AS (                       -- the account owner's profile
    SELECT d.account_id, c.gender, c.birth_date
    FROM stg.disp d
    JOIN stg.client c ON c.client_id = d.client_id
    WHERE d.role = 'Owner'
),
people AS (                      -- how many people use the account
    SELECT account_id, COUNT(*) AS n_people
    FROM stg.disp
    GROUP BY account_id
),
cards AS (                       -- best card held before the snapshot (1 junior, 2 classic, 3 gold)
    SELECT d.account_id,
           MAX(CASE cd.card_type WHEN 'gold' THEN 3 WHEN 'classic' THEN 2 WHEN 'junior' THEN 1 END) AS card_level
    FROM stg.card cd
    JOIN stg.disp d ON d.disp_id = cd.disp_id
    WHERE cd.issued_date < @snap
    GROUP BY d.account_id
),
loans AS (                       -- loans taken before the snapshot
    SELECT account_id,
           COUNT(*)             AS n_loans,
           SUM(amount)          AS loan_amount,
           SUM(monthly_payment) AS loan_monthly_payment
    FROM stg.loan
    WHERE loan_date < @snap
    GROUP BY account_id
),
ords AS (                        -- standing orders
    SELECT account_id,
           COUNT(*)    AS n_orders,
           SUM(amount) AS orders_amount,
           MAX(CASE WHEN order_purpose = 'Household' THEN 1 ELSE 0 END) AS has_household_order,
           MAX(CASE WHEN order_purpose = 'Insurance' THEN 1 ELSE 0 END) AS has_insurance_order
    FROM stg.orders
    GROUP BY account_id
),
tx AS (                          -- 12 months of transactions before the snapshot
    SELECT account_id,
        SUM(CASE WHEN is_bank_generated = 0 THEN 1 ELSE 0 END) AS n_tx_12m,
        SUM(CASE WHEN is_bank_generated = 0 AND trans_date >= DATEADD(MONTH, -3, @snap) THEN 1 ELSE 0 END) AS n_tx_3m,
        SUM(CASE WHEN is_bank_generated = 0 AND trans_date >= DATEADD(MONTH, -6, @snap)
                  AND trans_date < DATEADD(MONTH, -3, @snap) THEN 1 ELSE 0 END) AS n_tx_prev3m,
        COUNT(DISTINCT CASE WHEN is_bank_generated = 0
                            THEN YEAR(trans_date) * 100 + MONTH(trans_date) END) AS months_active_12m,
        SUM(CASE WHEN is_bank_generated = 0 AND trans_type = 'Credit'     THEN amount ELSE 0 END) AS money_in_12m,
        SUM(CASE WHEN is_bank_generated = 0 AND trans_type = 'Withdrawal' THEN amount ELSE 0 END) AS money_out_12m,
        SUM(CASE WHEN is_bank_generated = 0 AND trans_type = 'Credit'
                  AND trans_date >= DATEADD(MONTH, -3, @snap) THEN amount ELSE 0 END) AS money_in_3m,
        SUM(CASE WHEN is_bank_generated = 0 AND trans_type = 'Credit'
                  AND trans_date >= DATEADD(MONTH, -6, @snap)
                  AND trans_date <  DATEADD(MONTH, -3, @snap) THEN amount ELSE 0 END) AS money_in_prev3m,
        AVG(CASE WHEN is_bank_generated = 0 THEN amount END)                    AS avg_tx_amount,
        SUM(CASE WHEN operation = 'Cash withdrawal' THEN 1 ELSE 0 END)          AS n_cash_withdrawals_12m,
        SUM(CASE WHEN operation = 'Card withdrawal' THEN 1 ELSE 0 END)          AS n_card_withdrawals_12m,
        SUM(CASE WHEN operation = 'Transfer out'    THEN 1 ELSE 0 END)          AS n_transfers_out_12m,
        SUM(CASE WHEN operation = 'Transfer in'     THEN 1 ELSE 0 END)          AS n_transfers_in_12m,
        MAX(CASE WHEN purpose = 'Pension'   THEN 1 ELSE 0 END)                  AS receives_pension,
        MAX(CASE WHEN purpose = 'Household' THEN 1 ELSE 0 END)                  AS pays_household,
        SUM(CASE WHEN purpose = 'Sanction interest' THEN 1 ELSE 0 END)          AS n_sanction_12m,
        SUM(CASE WHEN balance_after < 0 THEN 1 ELSE 0 END)                      AS n_negative_balance_12m,
        MIN(balance_after)                                                      AS min_balance_12m
    FROM stg.trans
    WHERE trans_date >= DATEADD(MONTH, -12, @snap)
      AND trans_date <  @snap
    GROUP BY account_id
),
last_cust AS (                   -- last own transaction before the snapshot
    SELECT account_id, MAX(trans_date) AS last_cust_tx
    FROM stg.trans
    WHERE is_bank_generated = 0 AND trans_date < @snap
    GROUP BY account_id
),
month_end AS (                   -- month-end balances, 12 months before the snapshot
    SELECT account_id, trans_date, balance_after,
           ROW_NUMBER() OVER (PARTITION BY account_id, YEAR(trans_date), MONTH(trans_date)
                              ORDER BY trans_date DESC, trans_id DESC) AS rn
    FROM stg.trans
    WHERE trans_date >= DATEADD(MONTH, -12, @snap) AND trans_date < @snap
),
bal AS (
    SELECT account_id,
           AVG(balance_after) AS avg_balance_12m,
           AVG(CASE WHEN trans_date >= DATEADD(MONTH, -3, @snap) THEN balance_after END) AS avg_balance_3m,
           AVG(CASE WHEN trans_date >= DATEADD(MONTH, -6, @snap)
                     AND trans_date <  DATEADD(MONTH, -3, @snap) THEN balance_after END) AS avg_balance_prev3m
    FROM month_end
    WHERE rn = 1
    GROUP BY account_id
),
last_bal AS (                    -- balance on the snapshot date
    SELECT account_id, balance_after AS last_balance
    FROM (SELECT account_id, balance_after,
                 ROW_NUMBER() OVER (PARTITION BY account_id ORDER BY trans_date DESC, trans_id DESC) AS rn
          FROM stg.trans
          WHERE trans_date < @snap) x
    WHERE rn = 1
)
SELECT
    p.account_id,
    -- profile
    o.gender,
    DATEDIFF(YEAR, o.birth_date, @snap)              AS age,
    DATEDIFF(MONTH, a.open_date, @snap)              AS account_age_months,
    a.statement_frequency,
    ISNULL(pe.n_people, 1)                           AS n_people,
    -- district
    di.region,
    di.avg_salary                                    AS district_avg_salary,
    di.unemployment_96                               AS district_unemployment,
    di.urban_ratio                                   AS district_urban_ratio,
    -- products
    ISNULL(cd.card_level, 0)                         AS card_level,
    ISNULL(l.n_loans, 0)                             AS has_loan,
    ISNULL(l.loan_amount, 0)                         AS loan_amount,
    ISNULL(l.loan_monthly_payment, 0)                AS loan_monthly_payment,
    ISNULL(od.n_orders, 0)                           AS n_orders,
    ISNULL(od.orders_amount, 0)                      AS orders_amount,
    ISNULL(od.has_household_order, 0)                AS has_household_order,
    ISNULL(od.has_insurance_order, 0)                AS has_insurance_order,
    -- activity (12 months)
    ISNULL(t.n_tx_12m, 0)                            AS n_tx_12m,
    ISNULL(t.months_active_12m, 0)                   AS months_active_12m,
    ISNULL(t.money_in_12m, 0)                        AS money_in_12m,
    ISNULL(t.money_out_12m, 0)                       AS money_out_12m,
    t.avg_tx_amount,
    ISNULL(t.n_cash_withdrawals_12m, 0)              AS n_cash_withdrawals_12m,
    ISNULL(t.n_card_withdrawals_12m, 0)              AS n_card_withdrawals_12m,
    ISNULL(t.n_transfers_out_12m, 0)                 AS n_transfers_out_12m,
    ISNULL(t.n_transfers_in_12m, 0)                  AS n_transfers_in_12m,
    ISNULL(t.receives_pension, 0)                    AS receives_pension,
    ISNULL(t.pays_household, 0)                      AS pays_household,
    -- trends (last 3 months vs the 3 months before; 1 = no change, below 1 = falling)
    CAST(t.n_tx_3m AS FLOAT)        / NULLIF(t.n_tx_prev3m, 0)        AS tx_trend,
    CAST(t.money_in_3m AS FLOAT)    / NULLIF(t.money_in_prev3m, 0)    AS money_in_trend,
    CAST(b.avg_balance_3m AS FLOAT) / NULLIF(b.avg_balance_prev3m, 0) AS balance_trend,
    -- balance and stress
    b.avg_balance_12m,
    lb.last_balance,
    t.min_balance_12m,
    ISNULL(t.n_negative_balance_12m, 0)              AS n_negative_balance_12m,
    ISNULL(t.n_sanction_12m, 0)                      AS n_sanction_12m,
    -- recency
    DATEDIFF(DAY, lc.last_cust_tx, @snap)            AS days_since_last_tx,
    -- target
    p.churn
INTO mart.account_features
FROM pop p
JOIN stg.account a        ON a.account_id  = p.account_id
LEFT JOIN owner o         ON o.account_id  = p.account_id
LEFT JOIN people pe       ON pe.account_id = p.account_id
LEFT JOIN stg.district di ON di.district_id = a.district_id
LEFT JOIN cards cd        ON cd.account_id = p.account_id
LEFT JOIN loans l         ON l.account_id  = p.account_id
LEFT JOIN ords od         ON od.account_id = p.account_id
LEFT JOIN tx t            ON t.account_id  = p.account_id
LEFT JOIN last_cust lc    ON lc.account_id = p.account_id
LEFT JOIN bal b           ON b.account_id  = p.account_id
LEFT JOIN last_bal lb     ON lb.account_id = p.account_id;
GO

-- ===== CHECKS =====
-- 1. One row per customer (expect 4487 customers, 4487 unique, 200 churned)
SELECT COUNT(*) AS customers, COUNT(DISTINCT account_id) AS unique_accounts, SUM(churn) AS churned
FROM mart.account_features;

-- 2. First look: churn rate by a few features (value: 0 = no, 1 = yes; card: 1 junior, 2 classic, 3 gold)
SELECT 'Card level' AS feature, card_level AS value, COUNT(*) AS customers,
       CAST(AVG(churn * 100.0) AS DECIMAL(5,2)) AS churn_rate_pct
FROM mart.account_features GROUP BY card_level
UNION ALL
SELECT 'Receives pension', receives_pension, COUNT(*), CAST(AVG(churn * 100.0) AS DECIMAL(5,2))
FROM mart.account_features GROUP BY receives_pension
UNION ALL
SELECT 'Has loan', has_loan, COUNT(*), CAST(AVG(churn * 100.0) AS DECIMAL(5,2))
FROM mart.account_features GROUP BY has_loan
UNION ALL
SELECT 'Had negative balance', CASE WHEN n_negative_balance_12m > 0 THEN 1 ELSE 0 END, COUNT(*),
       CAST(AVG(churn * 100.0) AS DECIMAL(5,2))
FROM mart.account_features GROUP BY CASE WHEN n_negative_balance_12m > 0 THEN 1 ELSE 0 END
ORDER BY feature, value;

-- 3. Sample rows
SELECT TOP 10 * FROM mart.account_features;
