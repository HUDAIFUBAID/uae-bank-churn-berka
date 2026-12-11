# Bank Customer Churn & Retention Plan (Berka dataset, results in AED)

**Who will leave the bank, and is it worth keeping them?**
An end-to-end analytics project: SQL Server data pipeline → Python analysis and machine learning → Power BI dashboard → retention plan with ROI.

![Overview](screenshots/01_overview.png)

---

## Business questions

| # | Question | Answer |
|---|----------|--------|
| Q1 | How big is the problem? | **4.5%** of customers churned (200 of 4,487). Expected 3-year value lost: **AED 242K**, and 45% of it sits in one segment ("Cash-only, no bills"). |
| Q2 | Why do customers leave? | They don't use the account as their main bank. Customers with no bills paid or no standing orders are **about 8x** more likely to leave (12.4% vs 1.6%, 16.7% vs 2.1%). Every gap tested is significant (chi-square, p < 0.001). |
| Q3 | Can we spot them early? | Yes. A LightGBM model (ROC-AUC **0.905**) finds **55%** of churners in the riskiest 10% and **84%** in the riskiest 20%. |
| Q4 | Which offer pays back? | Campaign B (digital contact, AED 50 reward only if the customer stays) on the riskiest 20% returns **+AED 46K**. Campaign A (call + AED 150 cashback to everyone) **loses AED 106K**. B stays profitable in all 16 what-if scenarios. |

**Recommendation:** contact the 898 riskiest customers with Campaign B, in priority order, using the action recommended for their segment.

---

## Dashboard (Power BI)

| Page | What it shows |
|------|---------------|
| Overview | KPIs, churn rate by segment, value at risk by segment, actual churn by predicted risk decile, filters for region, gender and age |
| Why customers leave | Churn rate with and without six behaviour signals, churn by age and card type, model accuracy |
| Retention plan | Campaign A vs B, what-if profit table, and the 898-customer target list with recommended actions |

![Why customers leave](screenshots/02_why_customers_leave.png)
![Retention plan](screenshots/03_retention_plan.png)

---

## How it was built

```
Raw CSVs ──► SQL Server (raw → stg → mart) ──► Python notebooks ──► Power BI
 8 tables     cleaning, churn label,            EDA, segments,        3-page
 1M+ trans    37 features per customer          model, ROI            dashboard
```

### 1. SQL Server (`sql/`)
| Script | Purpose |
|--------|---------|
| `01_load_raw.sql` | Creates the `berka` database and bulk-loads the 8 raw CSV files into the `raw` schema |
| `02_staging.sql` | Cleans data into `stg`: converts YYMMDD dates, derives gender from birth number, translates Czech codes to English, flags bank-generated transactions |
| `03a_churn_rule_tests.sql` | Tests five candidate churn definitions |
| `03b_churn_label.sql` | Builds `mart.churn_label` with the chosen rule |
| `04_feature_mart.sql` | Builds `mart.account_features`: 37 features per customer, all from data before the snapshot date |

**Churn definition:** snapshot date 1 July 1998. A customer has churned if, comparing Jul–Dec 1998 with Jan–Jun 1998, **no money came into the account, or the average month-end balance fell by 50% or more**. A strict "no transactions at all" rule flagged only 0.1% of customers, too few to learn from.

### 2. Python (`notebooks/`)
| Notebook | Purpose |
|----------|---------|
| `01_connect_and_load` | Reads the feature mart from SQL Server |
| `02_eda_churn_drivers` | Chi-square and Mann-Whitney tests, churn driver charts |
| `03_segmentation` | K-means (k = 6) customer segments with business names |
| `04_churn_model` | LightGBM vs logistic regression, 5-fold stratified out-of-fold scores, SHAP explanations, calibrated risk deciles |
| `05_retention_roi` | Customer value, campaign A vs B, profit curve, sensitivity analysis, target list |
| `06_dashboard_data` | Exports a star schema (fact + 4 dimensions + summary tables) for Power BI |

### 3. Power BI (`dashboard/`)
- `bank_churn_dashboard.pbix`: the dashboard
- `data/`: the star-schema CSVs the dashboard reads
- `bank_churn_dark_theme.json`: custom dark theme

### Outputs
- `outputs/retention_target_list.csv`: 898 customers with priority, segment, churn probability, value and recommended action
- `outputs/charts/`: 12 analysis charts (EDA, segments, ROC/PR, SHAP, profit curve)
- `Bank_Churn_Project.pptx`: 14-slide presentation of the business questions, method and results

---

## Key assumptions (money)
- Customer value per year = 3% of average balance + 0.2% of money flows, over a 3-year horizon
- Currency converted from CZK to AED at 0.175 for illustration
- Base case: 25% of contacted churners are saved
- Campaign A: AED 25 contact + AED 150 cashback to every contacted customer
- Campaign B: AED 3 digital contact + AED 50 reward only for customers who stay

## Limitations
- Berka is a 1990s Czech bank; AED figures are illustrative
- Churn is a behaviour-based rule, not a recorded account closure
- Standing orders have no dates, so they are treated as current
- Campaign success rates and rewards are assumptions, tested in the what-if table

---

## How to run
1. Download the Berka dataset ([Kaggle: the-berka-dataset](https://www.kaggle.com/datasets/marceloventura/the-berka-dataset)) and put the 8 CSV files in `data/raw/`.
2. In SQL Server, run the scripts in `sql/` in order: `01` → `02` → `03a` → `03b` → `04`. In `01_load_raw.sql`, update the file path to your `data/raw` folder.
3. Run the notebooks `01` to `06` in order (Python 3.11; pandas, scikit-learn, lightgbm, shap, scipy, sqlalchemy, pyodbc, matplotlib, seaborn).
4. Open `dashboard/bank_churn_dashboard.pbix` in Power BI Desktop and refresh.

**Tools:** SQL Server · Python (pandas, scikit-learn, LightGBM, SHAP) · Power BI

**Author:** Hudaif Ubaid, Data Analyst
