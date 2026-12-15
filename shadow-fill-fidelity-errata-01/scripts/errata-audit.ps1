# ERRATA-01 supplementary audit (read-only).
# Reads the frozen ACCEPT-01 snapshot and produces:
#   ERRATA_SUPPLEMENT.json  - A-class LATE breakdown + entry-price recompute summary
#   ENTRY_PRICE_AUDIT.csv   - per-track entry price vs evidence walk / T0 frame
#
# Does NOT modify the original ACCEPT-01 snapshot, ledger or production.
[CmdletBinding()]
param(
    [string]$InputDir = "..",
    [string]$OutDir = "."
)

$ErrorActionPreference = "Stop"

function To-Dec([string]$s) {
    if ([string]::IsNullOrWhiteSpace($s)) { return $null }
    return [decimal]::Parse($s, [Globalization.CultureInfo]::InvariantCulture)
}

function Dec-Eq($a, $b) {
    if ($null -eq $a -or $null -eq $b) { return $false }
    return $a.CompareTo($b) -eq 0
}

# Half-even round to 6 dp, matching VENUE_SHARE_DP / Rounding::HalfEven.
function Round6([decimal]$v) {
    return [Math]::Round($v, 6, [MidpointRounding]::ToEven)
}

$in = (Resolve-Path $InputDir).Path
$out = $OutDir
if (-not (Test-Path $out)) { New-Item -ItemType Directory -Force -Path $out | Out-Null }

$trades = Get-Content (Join-Path $in "inputs\shadow_trades.jsonl") |
    ForEach-Object { $_ | ConvertFrom-Json }
$obs = Get-Content (Join-Path $in "inputs\shadow_fill_observations.jsonl") |
    ForEach-Object { $_ | ConvertFrom-Json }
$raw = Get-Content (Join-Path $in "audit_raw.json") -Raw | ConvertFrom-Json

# T0 frames keyed by slug|track_id
$t0ByKey = @{}
foreach ($o in ($obs | Where-Object { $_.observation_status -eq "T0" })) {
    $t0ByKey["$($o.slug)|$($o.track_id)"] = $o
}

# ---------------------------------------------------------------------------
# A. A-class LATE breakdown (original A/B/C/D grades are preserved, untouched)
# ---------------------------------------------------------------------------
$aTracks = $raw.tracks | Where-Object { $_.result -eq "A" }
$aByTrack = @{}
foreach ($g in @("250ms", "1000ms")) {
    $ag = $aTracks | Where-Object { $_.track -eq $g }
    $punct = $ag | Where-Object { $_.late_points -eq 0 }
    $late = $ag | Where-Object { $_.late_points -ge 1 }
    $aByTrack[$g] = [pscustomobject]@{
        A_total        = @($ag).Count
        A_punctual      = @($punct).Count
        A_with_late     = @($late).Count
        late_points_sum = ($ag | Measure-Object -Property late_points -Sum).Sum
    }
}

$aLateRows = foreach ($t in ($aTracks | Where-Object { $_.late_points -ge 1 })) {
    [pscustomobject]@{
        slug          = $t.slug
        track         = $t.track
        grade         = $t.result
        late_points   = $t.late_points
        post_statuses = $t.post_statuses
        post_delays   = $t.post_delays_ms
        max_delay_ms  = $t.max_delay_ms
    }
}

# Cross-check: late-point totals by grade (must match the frozen audit's 18)
$lateByGrade = @{}
foreach ($t in $raw.tracks) {
    if (-not $lateByGrade.ContainsKey($t.result)) { $lateByGrade[$t.result] = 0 }
    $lateByGrade[$t.result] += [int]$t.late_points
}

# ---------------------------------------------------------------------------
# B. Entry price vs T0 ask / execution-evidence walk
# ---------------------------------------------------------------------------
$priceRows = @()
$mismatchRows = @()

foreach ($tr in $trades) {
    foreach ($kp in $tr.tracks.PSObject.Properties.Name) {
        $tk = $tr.tracks.$kp
        if ($tk.status -ne "filled") { continue }

        $ev = $tk.evidence
        $w = $ev.walk
        $key = "$($tr.slug)|$kp"
        $t0 = $t0ByKey[$key]

        $entry = To-Dec $tk.entry_price
        $bestAsk = To-Dec $w.observed_best_ask
        $worst = To-Dec $w.worst_price
        $level0 = if ($w.levels.Count -ge 1) { To-Dec $w.levels[0].price } else { $null }
        $t0Ask = if ($t0) { To-Dec $t0.best_ask } else { $null }
        $t0Vwap = if ($t0) { To-Dec $t0.one_usd_ask_walk_vwap } else { $null }
        $gross = To-Dec $tk.gross_shares
        $stake = To-Dec $w.stake_usdc
        $levelsExamined = [int]$w.levels_examined

        $eqWorst = Dec-Eq $entry $worst
        $eqBest = Dec-Eq $entry $bestAsk
        $eqLevel0 = Dec-Eq $entry $level0
        $eqT0Ask = Dec-Eq $entry $t0Ask
        $eqT0Vwap = Dec-Eq $entry $t0Vwap

        # gross_shares = round6(stake / entry_price), half-even (shadow.rs:2803-2805)
        $grossRecomputed = $null
        $grossOk = $false
        $grossDiff = $null
        $tolShares = [decimal]0.000002
        if ($null -ne $stake -and $null -ne $entry -and $entry.CompareTo([decimal]::Zero) -gt 0) {
            $grossRecomputed = Round6([decimal]::Divide($stake, $entry))
            if ($null -ne $gross) {
                $grossDiff = [Math]::Abs($gross - $grossRecomputed)
                $grossOk = $grossDiff -le $tolShares
            }
        }

        $recompEntry = [bool]$ev.recomputation.entry_price
        $fillProvable = [bool]$ev.fill_provable
        $evLevel = $ev.evidence_level

        # Expected relation per simulator: entry = crossing (worst) level price;
        # when only one level is consumed, worst == best ask == level 0.
        $relationNote = if ($levelsExamined -eq 1) {
            "single-level walk: entry = best ask = crossing = level0"
        } else {
            "multi-level walk: entry = crossing (worst) level, may be above best ask"
        }

        $row = [pscustomobject]@{
            slug              = $tr.slug
            track             = $kp
            side              = $tr.side
            entry_price       = $tk.entry_price
            walk_best_ask     = $w.observed_best_ask
            walk_worst_price  = $w.worst_price
            walk_level0_price  = if ($w.levels.Count -ge 1) { $w.levels[0].price } else { "" }
            levels_examined   = $levelsExamined
            t0_obs_ask        = if ($t0) { $t0.best_ask } else { "" }
            t0_obs_vwap       = if ($t0) { $t0.one_usd_ask_walk_vwap } else { "" }
            gross_shares      = $tk.gross_shares
            gross_recomputed  = if ($null -ne $grossRecomputed) { $grossRecomputed.ToString() } else { "" }
            entry_eq_worst    = $eqWorst
            entry_eq_best_ask = $eqBest
            entry_eq_level0   = $eqLevel0
            entry_eq_t0_ask   = $eqT0Ask
            entry_eq_t0_vwap  = $eqT0Vwap
            gross_recompute_ok = $grossOk
            recomputation_entry_price = $recompEntry
            fill_provable     = $fillProvable
            evidence_level    = $evLevel
            relation          = $relationNote
        }
        $priceRows += $row

        $bad = -not ($eqWorst -and $eqBest -and $eqLevel0 -and $eqT0Ask -and $eqT0Vwap -and $grossOk -and $recompEntry -and $fillProvable)
        if ($bad) {
            $mismatchRows += $row
        }
    }
}

$supplement = [pscustomobject]@{
    task            = "DP-SHADOW-FILL-FIDELITY-ERRATA-01"
    based_on_run    = $raw.summary.run_id
    based_on_commit = "0bb3ee31187a5c608baecc1693d88345b06c17b2"
    note            = "Supplementary audit only. Original A/B/C/D grades and ACCEPT-01 artifacts are preserved unchanged."
    section_a = [pscustomobject]@{
        definition = "A-Punctual: grade A with zero LATE post-T0 point. A-With-Late: grade A carrying one or more LATE points (>50 ms delay). A is NOT equivalent to every observation hitting its target on time."
        A_total     = @($aTracks).Count
        A_punctual  = @($aTracks | Where-Object { $_.late_points -eq 0 }).Count
        A_with_late = @($aTracks | Where-Object { $_.late_points -ge 1 }).Count
        by_track    = $aByTrack
        late_points_by_grade = $lateByGrade
        a_with_late_rows = $aLateRows
    }
    section_b = [pscustomobject]@{
        filled_tracks          = @($priceRows).Count
        entry_eq_worst         = @($priceRows | Where-Object entry_eq_worst).Count
        entry_eq_best_ask      = @($priceRows | Where-Object entry_eq_best_ask).Count
        entry_eq_level0        = @($priceRows | Where-Object entry_eq_level0).Count
        entry_eq_t0_ask        = @($priceRows | Where-Object entry_eq_t0_ask).Count
        entry_eq_t0_vwap       = @($priceRows | Where-Object entry_eq_t0_vwap).Count
        gross_recompute_ok     = @($priceRows | Where-Object gross_recompute_ok).Count
        recomputation_entry_ok = @($priceRows | Where-Object recomputation_entry_price).Count
        fill_provable          = @($priceRows | Where-Object fill_provable).Count
        mismatch_count         = @($mismatchRows).Count
        relation_rule          = "Simulator walks ask levels ascending; crossing level's price is the FOK limit (entry). Entry = crossing (worst) level price; with one consumed level worst == best ask == level 0. Entry is NOT required to equal a later post-T0 observation ask."
        mismatches             = $mismatchRows
    }
}

$supplement | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $out "ERRATA_SUPPLEMENT.json") -Encoding utf8
$priceRows | Export-Csv -NoTypeInformation -Encoding utf8 (Join-Path $out "ENTRY_PRICE_AUDIT.csv")

Write-Output ("A total={0} punctual={1} with_late={2}" -f $supplement.section_a.A_total, $supplement.section_a.A_punctual, $supplement.section_a.A_with_late)
Write-Output ("B filled={0} mismatch={1} gross_ok={2} recompute_entry_ok={3}" -f $supplement.section_b.filled_tracks, $supplement.section_b.mismatch_count, $supplement.section_b.gross_recompute_ok, $supplement.section_b.recomputation_entry_ok)
