USE berka;

SELECT COUNT(*) AS customers,
       SUM(churn) AS churned,
       CAST(AVG(churn * 100.0) AS DECIMAL(5,2)) AS churn_rate_pct
FROM mart.churn_label;

SELECT churn_reason, COUNT(*) AS customers
FROM mart.churn_label
GROUP BY churn_reason
ORDER BY customers DESC;