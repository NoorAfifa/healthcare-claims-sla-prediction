-- ============================================================================
-- HEALTHCARE CLAIMS & 30-DAY SLA GRIEVANCE ANALYTICS (MYSQL 8)
-- Dataset: 100% Synthetic Simulated Data (Portfolio Project by Noor Afifa)
-- ============================================================================

CREATE DATABASE IF NOT EXISTS healthcare_sla;
USE healthcare_sla;

-- 1. QUICK DATA QUALITY CHECK
SELECT
    COUNT(*) AS total_cases,
    COUNT(DISTINCT case_id) AS unique_cases,
    SUM(CASE WHEN case_status = 'Closed' THEN 1 ELSE 0 END) AS closed_cases,
    SUM(CASE WHEN case_status IN ('Open', 'Escalated') THEN 1 ELSE 0 END) AS active_open_cases,
    SUM(CASE WHEN case_status IN ('Open', 'Escalated') AND ageing_days >= 23 THEN 1 ELSE 0 END) AS day23_critical_open
FROM fact_claims_grievances;

-- 2. OVERALL CLOSED 30-DAY SLA COMPLIANCE (Expected: 743/2138 = 34.8% breached)
SELECT
    COUNT(*) AS closed_cases,
    SUM(sla_breach_flag) AS breached_cases,
    ROUND(100.0 * SUM(sla_breach_flag) / COUNT(*), 1) AS breach_rate_pct,
    ROUND(100.0 * (1 - SUM(sla_breach_flag) / COUNT(*)), 1) AS sla_compliance_pct
FROM fact_claims_grievances
WHERE case_status = 'Closed';

-- 3. AGEING-BUCKET DISTRIBUTION (ACTIVE BACKLOG + CLOSED HISTORY)
SELECT
    case_status,
    ageing_bucket,
    COUNT(*) AS cases,
    ROUND(AVG(discrepancy_amount_usd), 2) AS avg_discrepancy_usd
FROM fact_claims_grievances
GROUP BY case_status, ageing_bucket
ORDER BY case_status, ageing_bucket;

-- 4. GRIEVANCE CATEGORY PARETO (Expected: Top 3 = 64.1% of all 2,200 cases)
WITH cat_stats AS (
    SELECT
        category,
        COUNT(*) AS total_cases,
        SUM(CASE WHEN case_status = 'Closed' THEN sla_breach_flag ELSE 0 END) AS closed_breaches,
        ROUND(AVG(ageing_days), 1) AS avg_ageing_days
    FROM fact_claims_grievances
    GROUP BY category
)
SELECT
    category,
    total_cases,
    ROUND(100.0 * total_cases / SUM(total_cases) OVER (), 1) AS pct_of_total,
    ROUND(100.0 * SUM(total_cases) OVER (
        ORDER BY total_cases DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) / SUM(total_cases) OVER (), 1) AS cumulative_pct,
    closed_breaches,
    avg_ageing_days
FROM cat_stats
ORDER BY total_cases DESC;

-- 5. EXAMINER WORKLOAD SKEW (Expected: 4 overloaded = 52.3% vs others = 17.8%)
SELECT
    CASE
        WHEN c.examiner_id IN ('EXM-03', 'EXM-06', 'EXM-09', 'EXM-12')
        THEN 'Overloaded Group (4 examiners)'
        ELSE 'Balanced Group (14 examiners)'
    END AS workload_group,
    COUNT(*) AS closed_cases,
    ROUND(AVG(c.examiner_queue_at_intake), 1) AS avg_queue_at_intake,
    SUM(c.sla_breach_flag) AS breached,
    ROUND(100.0 * SUM(c.sla_breach_flag) / COUNT(*), 1) AS breach_rate_pct
FROM fact_claims_grievances c
WHERE c.case_status = 'Closed'
GROUP BY workload_group;

-- Examiner-level leaderboard (great for coaching / balancing views in Power BI)
SELECT
    e.examiner_id,
    e.team,
    e.daily_closure_target,
    COUNT(*) AS closed_cases,
    ROUND(AVG(c.examiner_queue_at_intake), 1) AS avg_queue,
    ROUND(100.0 * SUM(c.sla_breach_flag) / COUNT(*), 1) AS breach_rate_pct,
    DENSE_RANK() OVER (ORDER BY SUM(c.sla_breach_flag) / COUNT(*) DESC) AS breach_risk_rank
FROM fact_claims_grievances c
JOIN dim_examiners e ON c.examiner_id = e.examiner_id
WHERE c.case_status = 'Closed'
GROUP BY e.examiner_id, e.team, e.daily_closure_target
ORDER BY breach_risk_rank;

-- 6. MISSING DOCUMENTS IMPACT (Expected: 52.3% vs 27.4% = 1.9x higher!)
SELECT
    CASE WHEN docs_missing_flag = 1 THEN 'Missing Docs at Intake' ELSE 'Complete Docs' END AS docs_status,
    COUNT(*) AS closed_cases,
    ROUND(AVG(ageing_days), 1) AS avg_days_to_close,
    ROUND(100.0 * SUM(sla_breach_flag) / COUNT(*), 1) AS breach_rate_pct
FROM fact_claims_grievances
WHERE case_status = 'Closed'
GROUP BY docs_missing_flag;

-- 7. ACTIVE DAY-23+ BREACH-RISK WATCHLIST (DAILY RESOLUTION QUEUE)
SELECT
    case_id,
    category,
    assigned_team,
    examiner_id,
    ageing_days,
    sla_target_days - ageing_days AS days_remaining,
    docs_missing_flag,
    reopened_flag,
    severity_score_1to4,
    discrepancy_amount_usd,
    DENSE_RANK() OVER (ORDER BY ageing_days DESC, severity_score_1to4 DESC, discrepancy_amount_usd DESC) AS triage_rank
FROM fact_claims_grievances
WHERE case_status IN ('Open', 'Escalated')
  AND ageing_days >= 23
ORDER BY triage_rank;
