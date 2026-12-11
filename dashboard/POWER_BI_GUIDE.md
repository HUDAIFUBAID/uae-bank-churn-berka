# Power BI dashboard – build guide

Dashboard file to create: `dashboard/bank_churn_dashboard.pbix`
Data: the CSV files in `dashboard/data/` (made by `notebooks/06_dashboard_data.ipynb`)

---

## The data model (star schema)

```
                 dim_segment                     dim_risk
           (segment_id, segment,          (risk_decile, risk_group,
         description, recommended_action)  risk_group_order, decile_churn_rate)
                      \                         /
                    1  \  *                 *  /  1
                        \                     /
                         \                   /
                          fact_customers
            (one row per customer: IDs, churn, scores,
             behaviour labels, value in AED, target flag)
                         /                   \
                    *   /  1             1  \   *
                       /                     \
                dim_age_band               dim_region
           (age_band_id, age_band)     (region_id, region)


 Not connected (already aggregated, used by their own visuals):
 campaign_comparison · campaign_sensitivity · model_metrics
```

**Why a star schema?**
- Text like segment names is stored **once** in a dimension, not 4,487 times in the fact table.
- Filters flow one way, from dimension → fact, so every visual filters consistently.
- This is the standard Power BI modelling practice, and recruiters look for it.

**Why are the 3 summary tables not connected?** They are already summarised (for example, one row per campaign). Joining them to customer-level data would be the wrong grain, so they feed their own visuals only.

---

## Part 1 – Load the data and theme

1. Open **Power BI Desktop** → **Blank report**.
2. **Home → Get data → Text/CSV**, and load each of these files (one at a time, **Load**):
   - `fact_customers.csv`
   - `dim_segment.csv`, `dim_risk.csv`, `dim_age_band.csv`, `dim_region.csv`
   - `campaign_comparison.csv`, `campaign_sensitivity.csv`, `model_metrics.csv`
3. **View → Themes → Browse for themes** → choose `dashboard\bank_churn_theme.json`.
4. Save now: **File → Save as** → `dashboard\bank_churn_dashboard.pbix`.

> If there is an old `customers.csv` in `dashboard\data`, do not use it: it was the earlier flat version. You can delete it.

---

## Part 2 – Build the relationships (Model view)

Click the **Model view** icon on the left (three connected boxes).

Power BI may create some relationships automatically. **Delete any it made to the 3 summary tables.** Then make sure exactly these 4 exist (drag the column from the dimension onto the same column in the fact table):

| From (dimension, "1" side) | To (fact, "*" side) | Cardinality | Filter direction |
|---|---|---|---|
| `dim_segment[segment_id]` | `fact_customers[segment_id]` | One to many | Single |
| `dim_risk[risk_decile]` | `fact_customers[risk_decile]` | One to many | Single |
| `dim_age_band[age_band_id]` | `fact_customers[age_band_id]` | One to many | Single |
| `dim_region[region_id]` | `fact_customers[region_id]` | One to many | Single |

Double-click each line to check its settings. Then **take a screenshot of the Model view** for GitHub: `dashboard\data_model.png`.

### Tidy up (makes the model look professional)
- In `fact_customers`, **hide** the ID columns: right-click `segment_id`, `age_band_id`, `region_id` → **Hide in report view** (users pick names from the dimensions instead).
- Arrange the tables in a star shape, with the fact in the middle.

### Column types and sorting (Data view, the table icon on the left)
- `fact_customers[churn_prob]`, `fact_customers[churn_score]`, `dim_risk[decile_churn_rate]` → **Percentage**
- `fact_customers[avg_balance_aed]`, `money_in_12m_aed`, `value_aed_year`, `value_at_risk_aed`, `expected_net_aed` → **Decimal number**, 0 decimals
- `fact_customers[priority]` → **Whole number**
- **Sort by column** (Column tools → Sort by column):
  - `dim_age_band[age_band]` → by `age_band_id`
  - `dim_risk[risk_group]` → by `risk_group_order`
  - `fact_customers[card_type]` → by `card_order`

---

## Part 3 – Measures (copy-paste)

Right-click `fact_customers` → **New measure**, paste one at a time:

```DAX
Customers = COUNTROWS(fact_customers)
```
```DAX
Churned = SUM(fact_customers[churn])
```
```DAX
Churn Rate = DIVIDE([Churned], [Customers])
```
```DAX
Overall Churn Rate = CALCULATE([Churn Rate], ALL(fact_customers))
```
```DAX
Share of Churners = DIVIDE([Churned], CALCULATE([Churned], ALL(fact_customers)))
```
```DAX
Value at Risk (AED) = SUM(fact_customers[value_at_risk_aed])
```
```DAX
Value at Risk Share = DIVIDE([Value at Risk (AED)], CALCULATE([Value at Risk (AED)], ALL(fact_customers)))
```
```DAX
Avg Value per Customer (AED) = AVERAGE(fact_customers[value_aed_year])
```
```DAX
Target Customers = CALCULATE([Customers], fact_customers[in_target_list] = "Yes")
```
```DAX
Expected Net (AED) = CALCULATE(SUM(fact_customers[expected_net_aed]), fact_customers[in_target_list] = "Yes")
```

Format: `Churn Rate`, `Overall Churn Rate`, `Share of Churners`, `Value at Risk Share` → **Percentage, 1 decimal**.
`Value at Risk (AED)`, `Expected Net (AED)`, `Avg Value per Customer (AED)` → **Whole number with thousands separator**.

Tip: create a folder for them: select all measures in Model view → Properties → **Display folder** = `Measures`.

---

## Part 4 – Page 1: "Overview"

Rename the page (double-click the tab at the bottom): **Overview**

| Visual | Fields |
|---|---|
| **Text box** (top) | Title: *Bank Customer Churn – Overview*. Subtitle: *4,487 customers · snapshot 1 July 1998 · churn = income or balance halved in the next 6 months* |
| **5 Cards** (one row) | `Customers` · `Churn Rate` · `Value at Risk (AED)` · `Target Customers` · `Expected Net (AED)` |
| **Clustered bar chart** | Y-axis: `dim_segment[segment]` · X-axis: `Churn Rate` · sort by Churn Rate descending · data labels on · Tooltips: `Overall Churn Rate`, `Share of Churners`. Title: *Churn rate by customer segment* |
| **Clustered bar chart** | Y-axis: `dim_segment[segment]` · X-axis: `Value at Risk (AED)` · sort descending · data labels on · Tooltip: `Value at Risk Share`. Title: *Value at risk by segment (AED, 3 years)* |
| **Clustered column chart** | X-axis: `dim_risk[risk_decile]` (Format → X-axis → Type → **Categorical**) · Y-axis: `Churn Rate` · data labels on. Title: *Actual churn rate by predicted risk decile (1 = riskiest)* |
| **3 Slicers** (Dropdown style) | `dim_region[region]` · `fact_customers[gender]` · `dim_age_band[age_band]` |

---

## Part 5 – Page 2: "Why customers leave"

| Visual | Fields |
|---|---|
| **Text box** | *Why customers leave – churn rate by behaviour (overall rate: 4.5%)* |
| **6 small Clustered bar charts** (2 rows × 3) | X-axis `Churn Rate`; Y-axis one of these `fact_customers` columns: `bills` · `standing_orders` · `transfers_out` · `overdraft` · `account_holders` · `income_type`. Data labels on. Give all the same X-axis maximum (Format → X-axis → Range → Maximum **0.2**) so they compare fairly |
| **Clustered column chart** | X-axis `dim_age_band[age_band]` · Y-axis `Churn Rate`. Title: *Churn rate by age* |
| **Clustered column chart** | X-axis `fact_customers[card_type]` · Y-axis `Churn Rate`. Title: *Churn rate by card type* |
| **Table** | `model_metrics[metric]`, `model_metrics[value]`. Title: *Prediction model (LightGBM, 5-fold cross-validated)* |

---

## Part 6 – Page 3: "Retention plan"

| Visual | Fields |
|---|---|
| **Text box** | *Retention plan – contact the riskiest 20% with a digital offer (reward paid only if the customer stays)* |
| **2 Cards** | `Target Customers` · `Expected Net (AED)` |
| **Clustered bar chart** | `campaign_comparison`: Y-axis `target` · Legend `campaign` · X-axis `expected_net_aed` (Sum). Data labels on. Title: *Campaign A vs B – expected net value (AED)* |
| **Matrix** | `campaign_sensitivity`: Rows `success_rate` · Columns `reward_aed` · Values `expected_net_aed` (Sum). **Format → Cell elements → Background color → on**. Title: *Campaign B on the top 20% – profit if assumptions change* |
| **Table** (big, bottom) | `fact_customers[priority]`, `fact_customers[account_id]`, `dim_segment[segment]`, `fact_customers[churn_prob]`, `fact_customers[value_aed_year]`, `fact_customers[expected_net_aed]`, `dim_segment[recommended_action]`. **Filters pane → this visual → `in_target_list` = Yes**. Sort by `priority` ascending (lowest first). Cell elements → **Data bars** on `expected_net_aed`. Title: *Retention target list (898 customers)* |
| **Slicer** | `dim_segment[segment]` (dropdown) |

> In the table, set `account_id` and `priority` to **Don't summarize** (click the arrow next to the field) so each customer shows on its own row.

---

## Part 7 – Finish

1. **File → Save** (`dashboard\bank_churn_dashboard.pbix`).
2. Screenshots for GitHub: on each page press **Windows + Shift + S**, select the page, paste into Paint and save as:
   - `dashboard\page1_overview.png`
   - `dashboard\page2_drivers.png`
   - `dashboard\page3_retention_plan.png`
   - `dashboard\data_model.png` (Model view)
3. Optional: **File → Export → Export to PDF** → `dashboard\bank_churn_dashboard.pdf`.

### Numbers to check (they should match)
- Customers **4,487** · Churn Rate **4.5%** · Value at Risk **AED 242,315** · Target Customers **898** · Expected Net **AED 46,346**
- Segment churn: Overdraft-stressed **18.0%** · Cash-only **10.5%** · Pensioners **0.1%**
- Risk decile 1 churn **24.5%** · decile 2 **12.9%**
- If a slicer selection makes the cards show the same number for every segment, a relationship is missing: go back to Part 2.
