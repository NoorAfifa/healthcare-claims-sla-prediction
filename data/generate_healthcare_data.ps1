# Deterministic synthetic Healthcare Claims & 30-Day SLA Grievance dataset generator
# 100% SYNTHETIC DATA - Zero real patient/policyholder/Sagility records

$ErrorActionPreference = "Stop"
$OutDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$rng = [System.Random]::new(20261224)

function Rand-Int([int]$min, [int]$max) { return $rng.Next($min, $max + 1) }
function Rand-Double([double]$min, [double]$max) { return $min + ($rng.NextDouble() * ($max - $min)) }
function Pick($arr) { return $arr[$rng.Next(0, $arr.Length)] }
function Pick-Weighted($items, $weights) {
    $total = 0; foreach ($w in $weights) { $total += $w }
    $r = $rng.NextDouble() * $total
    $acc = 0
    for ($i = 0; $i -lt $items.Length; $i++) {
        $acc += $weights[$i]
        if ($r -le $acc) { return $items[$i] }
    }
    return $items[$items.Length - 1]
}
function Csv-Esc($val) {
    if ($null -eq $val) { return "" }
    $s = [string]$val
    if ($s.Contains(",") -or $s.Contains('"') -or $s.Contains("`n")) {
        return '"' + $s.Replace('"', '""') + '"'
    }
    return $s
}
function Write-CsvRows($path, $headers, $rows) {
    $sw = [System.IO.StreamWriter]::new($path, $false, [System.Text.UTF8Encoding]::new($false))
    $sw.WriteLine(($headers -join ","))
    foreach ($row in $rows) {
        $line = ($headers | ForEach-Object { Csv-Esc $row[$_] }) -join ","
        $sw.WriteLine($line)
    }
    $sw.Close()
    Write-Host "Wrote $($rows.Count) rows -> $path"
}

# 1. DIM_EXAMINERS (18 fictional examiners across 3 teams)
$examiners = @()
$teams = @("Appeals Team A", "Grievances Team B", "Complex Escalations C")
$shifts = @("Morning", "Mid", "Late")
$exNames = @("Examiner-01","Examiner-02","Examiner-03","Examiner-04","Examiner-05","Examiner-06","Examiner-07","Examiner-08","Examiner-09","Examiner-10","Examiner-11","Examiner-12","Examiner-13","Examiner-14","Examiner-15","Examiner-16","Examiner-17","Examiner-18")
for ($i = 0; $i -lt 18; $i++) {
    $expMonths = Rand-Int 6 54
    $team = $teams[$i % 3]
    $cap = if ($expMonths -ge 30) { 22 } elseif ($expMonths -ge 16) { 19 } else { 15 }
    $examiners += [ordered]@{
        examiner_id = "EXM-{0:D2}" -f ($i + 1)
        examiner_code = $exNames[$i]
        team = $team
        shift = $shifts[$i % 3]
        tenure_months = $expMonths
        daily_closure_target = $cap
    }
}

# 2. FACT_CLAIMS_GRIEVANCES (2,200 cases + 40 duplicate staging quirks)
$categories = @(
    "Claim Amount / Payment Variation",
    "Coverage Denial Appeal",
    "Hospital Care & Treatment Grievance",
    "Pre-Authorization Delay",
    "Duplicate / Billing Coding Error",
    "Out-of-Network Provider Dispute",
    "Pharmacy Reimbursement Issue",
    "Member Correspondence Error"
)
$catWeights = @(26, 22, 16, 11, 9, 7, 5, 4) # Top 3 = 64%
$channels = @("Phone", "Email / Portal", "Written Mail", "Provider Escalation")
$chanWeights = @(34, 30, 20, 16)
$planTypes = @("Standard Advantage", "Senior Plus", "Comprehensive Care", "Basic Plan")
$regions = @("Region North", "Region South", "Region East", "Region West")

$startDate = [datetime]"2025-07-01"
$cutoffDate = [datetime]"2026-12-20"
$rows = @()
$mlData = @()

for ($c = 1; $c -le 2200; $c++) {
    $caseId = "CLM-{0:D5}" -f $c
    $dayOffset = Rand-Int 0 530
    $intakeDate = $startDate.AddDays($dayOffset)
    $cat = Pick-Weighted $categories $catWeights
    $chan = Pick-Weighted $channels $chanWeights
    $plan = Pick $planTypes
    $reg = Pick $regions

    # Intentionally skewed examiner assignment (Complex Escalations & 4 examiners overloaded!)
    $exIdx = if ($rng.NextDouble() -lt 0.36) { Pick @(2, 5, 8, 11) } else { Rand-Int 0 17 }
    $ex = $examiners[$exIdx]
    $isOverloaded = ($exIdx -in @(2, 5, 8, 11))

    $claimAmt = switch ($cat) {
        "Coverage Denial Appeal" { [math]::Round((Rand-Double 850 18500), 2) }
        "Hospital Care & Treatment Grievance" { [math]::Round((Rand-Double 400 12000), 2) }
        "Out-of-Network Provider Dispute" { [math]::Round((Rand-Double 1200 15000), 2) }
        "Claim Amount / Payment Variation" { [math]::Round((Rand-Double 180 4800), 2) }
        default { [math]::Round((Rand-Double 90 2600), 2) }
    }
    $paidDiff = if ($cat -eq "Claim Amount / Payment Variation" -or $cat -eq "Duplicate / Billing Coding Error") {
        [math]::Round($claimAmt * (Rand-Double 0.12 0.55), 2)
    } else {
        [math]::Round($claimAmt * (Rand-Double 0.0 0.18), 2)
    }

    $docsMissing = $(if ($rng.NextDouble() -lt 0.28) { 1 } else { 0 })
    $reopened = $(if ($rng.NextDouble() -lt 0.16) { 1 } else { 0 })
    $severityScore = switch ($cat) {
        "Coverage Denial Appeal" { 3 }
        "Hospital Care & Treatment Grievance" { 3 }
        "Out-of-Network Provider Dispute" { 2 }
        "Pre-Authorization Delay" { 2 }
        "Claim Amount / Payment Variation" { 2 }
        default { 1 }
    }
    if ($claimAmt -gt 6000) { $severityScore = [math]::Min(4, $severityScore + 1) }

    $activeQueueAtIntake = if ($isOverloaded) { Rand-Int 88 128 } else { Rand-Int 48 87 }
    $touchpoints = Rand-Int 1 5 + $docsMissing * 2 + $reopened * 2

    # True underlying SLA breach risk log-odds (realistic operations drivers!)
    $z = -3.35 +
         (1.45 * $docsMissing) +
         (1.30 * $reopened) +
         (0.032 * ($activeQueueAtIntake - 70)) +
         (0.55 * ($severityScore - 1)) +
         (0.70 * $(if ($isOverloaded) { 1 } else { 0 })) +
         (0.42 * $(if ($cat -in @("Coverage Denial Appeal","Hospital Care & Treatment Grievance")) { 1 } else { 0 })) +
         (0.28 * $(if ($chan -eq "Provider Escalation") { 1 } else { 0 })) +
         (Rand-Double (-0.55) 0.55)
    $breachProbTrue = 1.0 / (1.0 + [math]::Exp(-$z))
    $willBreach = ($rng.NextDouble() -lt $breachProbTrue)

    $slaTarget = 30
    $isOpen = ($intakeDate -ge [datetime]"2026-11-18") -and ($rng.NextDouble() -lt 0.62)

    if ($isOpen) {
        $ageDays = [math]::Max(1, [math]::Floor(($cutoffDate - $intakeDate).TotalDays))
        $closedStr = ""
        $status = if ($ageDays -ge 23) { "Escalated" } else { "Open" }
        $breachFlag = if ($ageDays -gt $slaTarget) { 1 } else { 0 }
        $slaStatus = if ($ageDays -gt $slaTarget) { "Breached" }
                     elseif ($ageDays -ge 23) { "At Risk (23-30d)" }
                     else { "Within SLA" }
        $outcome = "Pending"
        $csat = ""
    } else {
        if ($willBreach) {
            $ageDays = Rand-Int 31 49
            $breachFlag = 1
            $slaStatus = "Breached"
        } else {
            $ageDays = Rand-Int 6 30
            $breachFlag = 0
            $slaStatus = "Met"
        }
        $closedDate = $intakeDate.AddDays($ageDays)
        $closedStr = $closedDate.ToString("yyyy-MM-dd")
        $status = "Closed"
        $outcome = if ($cat -eq "Coverage Denial Appeal") { Pick-Weighted @("Overturned", "Upheld", "Partial Adjustment") @(38, 44, 18) }
                   else { Pick-Weighted @("Resolved - Paid", "Resolved - Explanation Sent", "Adjusted") @(46, 34, 20) }
        $csat = if ($ageDays -le 15) { Pick @(4, 5, 5) }
                elseif ($ageDays -le 25) { Pick @(3, 4, 4) }
                elseif ($ageDays -le 30) { Pick @(2, 3, 4) }
                else { Pick @(1, 2, 2, 3) }
    }

    $daysBucket = if ($ageDays -le 7) { "0-7 Days" }
                  elseif ($ageDays -le 15) { "8-15 Days" }
                  elseif ($ageDays -le 22) { "16-22 Days" }
                  elseif ($ageDays -le 30) { "23-30 Days (Critical)" }
                  else { "30+ Days (Breached)" }

    $row = [ordered]@{
        case_id = $caseId
        intake_date = $intakeDate.ToString("yyyy-MM-dd")
        closed_date = $closedStr
        case_status = $status
        ageing_days = $ageDays
        ageing_bucket = $daysBucket
        sla_target_days = $slaTarget
        sla_status = $slaStatus
        sla_breach_flag = $breachFlag
        category = $cat
        intake_channel = $chan
        plan_type = $plan
        region = $reg
        examiner_id = $ex.examiner_id
        assigned_team = $ex.team
        examiner_queue_at_intake = $activeQueueAtIntake
        severity_score_1to4 = $severityScore
        docs_missing_flag = $docsMissing
        reopened_flag = $reopened
        claim_amount_usd = $claimAmt
        discrepancy_amount_usd = $paidDiff
        outreach_touches = $touchpoints
        resolution_outcome = $outcome
        csat_score_1to5 = $csat
    }
    $rows += $row

    if ($status -eq "Closed") {
        $mlData += [pscustomobject]@{
            y = [double]$breachFlag
            x1 = [double]$docsMissing
            x2 = [double]$reopened
            x3 = ([double]$activeQueueAtIntake - 70.0) / 20.0
            x4 = ([double]$severityScore - 2.0)
            x5 = $(if ($isOverloaded) { 1.0 } else { 0.0 })
            x6 = $(if ($cat -in @("Coverage Denial Appeal","Hospital Care & Treatment Grievance")) { 1.0 } else { 0.0 })
            x7 = $(if ($chan -eq "Provider Escalation") { 1.0 } else { 0.0 })
        }
    }
}

Write-CsvRows (Join-Path $OutDir "dim_examiners.csv") @("examiner_id","examiner_code","team","shift","tenure_months","daily_closure_target") $examiners
Write-CsvRows (Join-Path $OutDir "fact_claims_grievances.csv") @("case_id","intake_date","closed_date","case_status","ageing_days","ageing_bucket","sla_target_days","sla_status","sla_breach_flag","category","intake_channel","plan_type","region","examiner_id","assigned_team","examiner_queue_at_intake","severity_score_1to4","docs_missing_flag","reopened_flag","claim_amount_usd","discrepancy_amount_usd","outreach_touches","resolution_outcome","csat_score_1to5") $rows

# 3. Fit REAL Logistic Regression (70/30 deterministic split, gradient descent) & report exact metrics!
$nTotal = $mlData.Count
$nTrain = [math]::Floor($nTotal * 0.70)
$train = $mlData[0..($nTrain - 1)]
$test  = $mlData[$nTrain..($nTotal - 1)]

$w = @(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
$lr = 0.08
for ($ep = 0; $ep -lt 550; $ep++) {
    $grad = @(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    foreach ($r in $train) {
        $dot = $w[0] + $w[1]*$r.x1 + $w[2]*$r.x2 + $w[3]*$r.x3 + $w[4]*$r.x4 + $w[5]*$r.x5 + $w[6]*$r.x6 + $w[7]*$r.x7
        $p = 1.0 / (1.0 + [math]::Exp(-[math]::Max(-20, [math]::Min(20, $dot))))
        $err = $p - $r.y
        $grad[0] += $err
        $grad[1] += $err * $r.x1
        $grad[2] += $err * $r.x2
        $grad[3] += $err * $r.x3
        $grad[4] += $err * $r.x4
        $grad[5] += $err * $r.x5
        $grad[6] += $err * $r.x6
        $grad[7] += $err * $r.x7
    }
    for ($j = 0; $j -lt 8; $j++) { $w[$j] -= $lr * ($grad[$j] / $train.Count) }
}

$tp = 0; $fp = 0; $tn = 0; $fn = 0
$scored = @()
$threshold = 0.35 # Operations-friendly early-warning threshold prioritizing recall
foreach ($r in $test) {
    $dot = $w[0] + $w[1]*$r.x1 + $w[2]*$r.x2 + $w[3]*$r.x3 + $w[4]*$r.x4 + $w[5]*$r.x5 + $w[6]*$r.x6 + $w[7]*$r.x7
    $p = 1.0 / (1.0 + [math]::Exp(-[math]::Max(-20, [math]::Min(20, $dot))))
    $pred = if ($p -ge $threshold) { 1 } else { 0 }
    if ($pred -eq 1 -and $r.y -eq 1) { $tp++ }
    elseif ($pred -eq 1 -and $r.y -eq 0) { $fp++ }
    elseif ($pred -eq 0 -and $r.y -eq 0) { $tn++ }
    else { $fn++ }
    $scored += [pscustomobject]@{ p = $p; y = [int]$r.y }
}
$prec = [math]::Round(100.0 * $tp / ($tp + $fp), 1)
$rec  = [math]::Round(100.0 * $tp / ($tp + $fn), 1)
$f1   = [math]::Round(2.0 * ($prec * $rec) / ($prec + $rec), 1)
$flaggedPct = [math]::Round(100.0 * ($tp + $fp) / $test.Count, 1)

# Exact ROC-AUC via Mann-Whitney U
$pos = ($scored | Where-Object { $_.y -eq 1 })
$neg = ($scored | Where-Object { $_.y -eq 0 })
$aucPairs = 0.0
foreach ($a in $pos) {
    foreach ($b in $neg) {
        if ($a.p -gt $b.p) { $aucPairs += 1.0 }
        elseif ($a.p -eq $b.p) { $aucPairs += 0.5 }
    }
}
$auc = [math]::Round($aucPairs / ($pos.Count * $neg.Count), 3)

# Summary stats
$closed = $rows | Where-Object { $_.case_status -eq "Closed" }
$openAll = $rows | Where-Object { $_.case_status -in @("Open", "Escalated") }
$breachedClosed = ($closed | Where-Object { $_.sla_breach_flag -eq 1 }).Count
$openRisk = ($openAll | Where-Object { $_.ageing_days -ge 23 }).Count
$top3 = ($rows | Group-Object { $_.category } | Sort-Object Count -Descending | Select-Object -First 3)
$top3Sum = ($top3 | Measure-Object -Property Count -Sum).Sum
$overloadedCases = $closed | Where-Object { $_.examiner_id -in @("EXM-03","EXM-06","EXM-09","EXM-12") }
$normalCases = $closed | Where-Object { $_.examiner_id -notin @("EXM-03","EXM-06","EXM-09","EXM-12") }
$ovBreach = [math]::Round(100.0 * ($overloadedCases | Where-Object { $_.sla_breach_flag -eq 1 }).Count / $overloadedCases.Count, 1)
$nmBreach = [math]::Round(100.0 * ($normalCases | Where-Object { $_.sla_breach_flag -eq 1 }).Count / $normalCases.Count, 1)
$docsYes = $closed | Where-Object { $_.docs_missing_flag -eq 1 }
$docsNo = $closed | Where-Object { $_.docs_missing_flag -eq 0 }
$docsYesBr = [math]::Round(100.0 * ($docsYes | Where-Object { $_.sla_breach_flag -eq 1 }).Count / $docsYes.Count, 1)
$docsNoBr = [math]::Round(100.0 * ($docsNo | Where-Object { $_.sla_breach_flag -eq 1 }).Count / $docsNo.Count, 1)

Write-Output "=== HEALTHCARE CLAIMS VERIFIED METRICS ==="
Write-Output "TOTAL_CASES=$($rows.Count) CLOSED=$($closed.Count) OPEN_ACTIVE=$($openAll.Count) OPEN_DAY23PLUS=$openRisk"
Write-Output "CLOSED_BREACHED=$breachedClosed CLOSED_BREACH_RATE=$([math]::Round(100.0*$breachedClosed/$closed.Count,1))%"
Write-Output "TOP3_CATEGORIES_SHARE=$([math]::Round(100.0*$top3Sum/$rows.Count,1))%"
$top3 | ForEach-Object { Write-Output "  - $($_.Name): $($_.Count)" }
Write-Output "OVERLOADED_EXAMINERS_BREACH=$ovBreach% vs OTHERS=$nmBreach%"
Write-Output "MISSING_DOCS_BREACH=$docsYesBr% vs COMPLETE_DOCS=$docsNoBr%"
Write-Output "LOGREG_TEST_N=$($test.Count) THRESHOLD=$threshold"
Write-Output "TP=$tp FP=$fp TN=$tn FN=$fn"
Write-Output "FLAGGED_HIGH_RISK_PCT=$flaggedPct% PRECISION=$prec% RECALL=$rec% F1=$f1% ROC_AUC=$auc"
