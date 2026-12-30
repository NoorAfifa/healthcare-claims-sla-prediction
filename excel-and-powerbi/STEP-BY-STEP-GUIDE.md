# Excel & Power BI Step-by-Step Build Guide — Healthcare Claims SLA

## Part A: Quick Excel Audit & PivotTables (10 Minutes)
1. Open `data/fact_claims_grievances.csv` in Excel.
2. Add a PivotTable checking:
   - Rows: `category` → Values: `Count of case_id` → confirms **Top 3 = 64.1% (`585 + 492 + 334 = 1,411 / 2,200`)**.
   - Filter: `case_status = Closed` | Rows: `docs_missing_flag` → Values: `Average of sla_breach_flag` (%) → confirms **`52.3%` vs `27.4%`**.
   - Filter: `case_status = Open` or `Escalated` | Rows: `ageing_bucket` → shows **`30` Day-23+ critical cases**!

---

## Part B: Power BI Star Schema (5 Minutes)
1. Load `dim_examiners.csv` and `fact_claims_grievances.csv` (and optionally `scored_active_queue.csv` exported from the Python notebook!).
2. Verify **1-to-Many (`1 → *`)** relationship:
   - `dim_examiners[examiner_id]` **1 → \*** `fact_claims_grievances[examiner_id]`

---

## Part C: Copy-Paste DAX Measures
```dax
Total Cases = COUNTROWS(fact_claims_grievances)

Closed Breach Rate % =
DIVIDE(
    CALCULATE(SUM(fact_claims_grievances[sla_breach_flag]), fact_claims_grievances[case_status] = "Closed"),
    CALCULATE(COUNTROWS(fact_claims_grievances), fact_claims_grievances[case_status] = "Closed")
)

SLA Compliance % = 1 - [Closed Breach Rate %]

Active Open Queue =
CALCULATE(
    COUNTROWS(fact_claims_grievances),
    fact_claims_grievances[case_status] IN {"Open", "Escalated"}
)

Day-23+ Critical Open =
CALCULATE(
    COUNTROWS(fact_claims_grievances),
    fact_claims_grievances[case_status] IN {"Open", "Escalated"},
    fact_claims_grievances[ageing_days] >= 23
)
```

---

## Part D: 3-Page Dashboard Blueprint
- **Page 1 — SLA Executive Overview:** 4 KPI cards (`Total Cases`, `Closed Breach Rate %`, `Active Open Queue`, `Day-23+ Critical`) + Ageing-Bucket bar chart + Monthly breach trend.
- **Page 2 — Workload & Root-Cause Diagnostics:** Examiner breach-rate bar chart (highlight `EXM-03`, `06`, `09`, `12` in red/amber!) + `Missing Docs` vs `Complete Docs` visual + Category Pareto chart (`64.1%` top 3).
- **Page 3 — Daily Triage Queue:** Table of the **`30` Day-23+ critical open cases** sorted by `ageing_days` DESC and `discrepancy_amount_usd` DESC (plus `predicted_breach_prob` once you load `scored_active_queue.csv`!).
