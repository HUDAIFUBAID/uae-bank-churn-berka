-- =====================================================================
-- Step 1: Load the 8 raw Berka CSV files into SQL Server (schema: raw)
-- Source: Kaggle "The Berka Dataset" (CC0). Separator ; , header row, CRLF.
-- Every column loaded as text; types are fixed in 02_staging.sql
-- =====================================================================
IF DB_ID('berka') IS NULL CREATE DATABASE berka;
GO
USE berka;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'raw') EXEC('CREATE SCHEMA raw');
GO

DROP TABLE IF EXISTS raw.account, raw.client, raw.disp, raw.orders, raw.trans, raw.loan, raw.card, raw.district;

CREATE TABLE raw.account  (account_id VARCHAR(20), district_id VARCHAR(20), frequency VARCHAR(50), [date] VARCHAR(20));
CREATE TABLE raw.client   (client_id VARCHAR(20), birth_number VARCHAR(20), district_id VARCHAR(20));
CREATE TABLE raw.disp     (disp_id VARCHAR(20), client_id VARCHAR(20), account_id VARCHAR(20), [type] VARCHAR(20));
CREATE TABLE raw.orders   (order_id VARCHAR(20), account_id VARCHAR(20), bank_to VARCHAR(10), account_to VARCHAR(20),
                           amount VARCHAR(20), k_symbol VARCHAR(20));
CREATE TABLE raw.trans    (trans_id VARCHAR(20), account_id VARCHAR(20), [date] VARCHAR(20), [type] VARCHAR(20),
                           operation VARCHAR(50), amount VARCHAR(20), balance VARCHAR(20), k_symbol VARCHAR(20),
                           bank VARCHAR(10), account VARCHAR(20));
CREATE TABLE raw.loan     (loan_id VARCHAR(20), account_id VARCHAR(20), [date] VARCHAR(20), amount VARCHAR(20),
                           duration VARCHAR(10), payments VARCHAR(20), status VARCHAR(5));
CREATE TABLE raw.card     (card_id VARCHAR(20), disp_id VARCHAR(20), [type] VARCHAR(20), issued VARCHAR(30));
CREATE TABLE raw.district (a1 VARCHAR(10), a2 VARCHAR(50), a3 VARCHAR(50), a4 VARCHAR(20), a5 VARCHAR(10), a6 VARCHAR(10),
                           a7 VARCHAR(10), a8 VARCHAR(10), a9 VARCHAR(10), a10 VARCHAR(10), a11 VARCHAR(10), a12 VARCHAR(10),
                           a13 VARCHAR(10), a14 VARCHAR(10), a15 VARCHAR(10), a16 VARCHAR(10));
GO

BULK INSERT raw.account  FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\account.csv'  WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.client   FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\client.csv'   WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.disp     FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\disp.csv'     WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.orders   FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\order.csv'    WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.trans    FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\trans.csv'    WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.loan     FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\loan.csv'     WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.card     FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\card.csv'     WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
BULK INSERT raw.district FROM 'C:\Users\hudai\Desktop\uae-bank-churn-berka\data\raw\district.csv' WITH (FORMAT='CSV', FIELDTERMINATOR=';', FIELDQUOTE='"', FIRSTROW=2, ROWTERMINATOR='0x0d0a');
GO

SELECT 'account' AS tbl, COUNT(*) AS n FROM raw.account UNION ALL
SELECT 'client',   COUNT(*) FROM raw.client   UNION ALL
SELECT 'disp',     COUNT(*) FROM raw.disp     UNION ALL
SELECT 'orders',   COUNT(*) FROM raw.orders   UNION ALL
SELECT 'trans',    COUNT(*) FROM raw.trans    UNION ALL
SELECT 'loan',     COUNT(*) FROM raw.loan     UNION ALL
SELECT 'card',     COUNT(*) FROM raw.card     UNION ALL
SELECT 'district', COUNT(*) FROM raw.district;

SELECT MIN([date]) AS first_date, MAX([date]) AS last_date FROM raw.trans;