# Healthcare Claims — SLA Breach Risk & Grievance Analytics

> **Data Disclaimer:** All CSV files in `data/` are **100% synthetically generated** for analytics portfolio demonstration. Zero real patient, policyholder, or employer records are included.

## 1. Business Problem
Healthcare grievance and insurance appeal teams operate under strict **30-day regulatory SLAs**. Waiting until **Day 23+** to escalate ageing cases guarantees overdue breaches, rework, and member dissatisfaction.

This project answers 3 core operational questions:
1. **Which grievance categories and examiners** drive the majority of 30-day SLA breaches?
2. **How much does missing intake documentation** delay case closure?
3. **Can we predict SLA breach risk on Day 1** using Logistic Regression so managers rebalance queues proactively?

---

## 2. Verified Key Findings (`2,200` Cases · `18` Examiners)

| Area | Metric / Insight |
| :--- | :--- |
| **Overall 30-Day SLA** | **743 / 2,138** closed cases breached (**34.8%** breach rate) |
| **Active Backlog Snapshot** | **62** open cases, including **30 Day-23+ critical** (`Escalated`) |
| **Pareto Top 3 Categories** | Drive **64.1%** of volume: *Claim Amount / Payment Variation* (**585**), *Coverage Denial Appeal* (**492**), *Hospital Care & Treatment Grievance* (**334**) |
| **Examiner Workload Skew** | **4 overloaded examiners** (`EXM-03`, `06`, `09`, `12`) breach at **52.3%** vs **17.8%** others (**2.9× higher!**) |
| **Missing Docs Impact** | Missing docs breach at **52.3%** vs **27.4%** complete docs (**1.9× higher!**) |
| **Logistic Regression Model** | **ROC-AUC `0.803`** · **Recall `71.9%`** · Precision `58.0%` · F1 `64.2%` (`threshold = 0.35`, `n = 642` test cases; **41.9%** flagged high-risk) |

*(Note: When running in Python `scikit-learn` with L2 regularization, metrics may vary by ±1–2% — exact script outputs are printed directly inside the notebook.)*

---

## 3. Business Recommendations
1. **Cap active queues at `≤85` cases per examiner** by rebalancing work from the 4 overloaded examiners.
2. **Trigger automated Day-5 missing-document nudges** so appeals don't stall past Day 15.
3. **Route all Day-1 flagged high-risk cases (`41.9%`)** into a priority fast-track lane rather than reacting on Day 23.

---

## 4. Folder Structure
```text
healthcare-claims-sla-prediction/
├── README.md                          ← You are here
├── data/
│   ├── DATA-DICTIONARY.md             ← Column guide for both CSV tables
│   ├── dim_examiners.csv              ← 18 examiners across 3 resolution teams
│   ├── fact_claims_grievances.csv     ← 2,200 grievance & appeal cases (30-day SLA)
│   └── generate_healthcare_data.ps1   ← Reproducible generator script
├── sql/
│   └── 01_mysql_sla_analysis.sql      ← MySQL 8 queries (Pareto, workload skew, Day-23+ watchlist)
├── python/
│   └── sla_breach_prediction.ipynb    ← Complete EDA + Logistic Regression + ROC curve + queue export
└── excel-and-powerbi/
    └── STEP-BY-STEP-GUIDE.md          ← PivotTables, DAX measures & 3-page dashboard wireframe
```

## 5. How to Run
- **Python (Google Colab / Jupyter):** Upload `python/sla_breach_prediction.ipynb` + both CSVs from `data/` → click **Runtime → Run All**.
- **MySQL 8:** Import both CSVs into `healthcare_sla` DB → run `sql/01_mysql_sla_analysis.sql`.
- **Excel / Power BI:** Follow `excel-and-powerbi/STEP-BY-STEP-GUIDE.md`.

---
**Author:** [Noor Afifa](https://www.linkedin.com/in/noor-afifa-7289b8249) · [Portfolio](https://noorafifa.github.io) · [GitHub](https://github.com/NoorAfifa)
