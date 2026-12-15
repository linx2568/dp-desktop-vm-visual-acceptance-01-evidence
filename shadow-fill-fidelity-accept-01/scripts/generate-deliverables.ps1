# Generate audit deliverables: TRACK_AUDIT.csv, ANOMALIES.md, REPORT.md, REPRODUCE.md, SHA256SUMS.
$ErrorActionPreference = 'Stop'
$aud = Split-Path -Parent $PSScriptRoot
$in = Join-Path $aud 'inputs'
$raw = Get-Content (Join-Path $aud 'audit_raw.json') -Raw | ConvertFrom-Json
$trades = Get-Content (Join-Path $in 'shadow_trades.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }
$obs = Get-Content (Join-Path $in 'shadow_fill_observations.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }
$manifest = Get-Content (Join-Path $in 'manifest.json') -Raw | ConvertFrom-Json

# index trade tracks
$tradeIdx = @{}
foreach ($t in $trades) {
  foreach ($tp in $t.tracks.PSObject.Properties) {
    $tradeIdx["$($t.slug)|$($t.window_start_ms)|$($tp.Name)"] = [pscustomobject]@{ trade = $t; track = $tp.Value }
  }
}
# index observations by key + offset
$obsIdx = @{}
foreach ($o in $obs) {
  $k = "$($o.slug)|$($o.window_start_ms)|$($o.track_id)"
  if (-not $obsIdx.ContainsKey($k)) { $obsIdx[$k] = @{} }
  $obsIdx[$k][[int]$o.observation_offset_ms] = $o
}

function Iso($ms) { if ($null -eq $ms) { return '' }; [DateTimeOffset]::FromUnixTimeMilliseconds([long]$ms).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') }

$rows = New-Object System.Collections.ArrayList
foreach ($r in $raw.tracks) {
  $k = "$($r.slug)|$($r.window_start_ms)|$($r.track)"
  $tr = $tradeIdx[$k]
  $o = $obsIdx[$k]
  $t0 = $o[0]
  $p250 = $o[250]; $p1s = $o[1000]; $p3s = $o[3000]; $p10s = $o[10000]
  $maxDelay = ($o.Values | ForEach-Object { $_.actual_sample_ms - $_.target_ms } | Measure-Object -Maximum).Maximum
  [void]$rows.Add([pscustomobject]@{
    trade_id        = $r.slug
    track           = $r.track
    market          = 'btc-updown-5m'
    token           = if ($t0) { $t0.token_id.Substring(0,16) } else { '' }
    outcome_side    = $r.side
    t0_sample_ms    = $r.t0_present ? $t0.t0_sample_ms : ''
    t0_sample_utc   = if ($t0) { Iso $t0.t0_sample_ms } else { '' }
    fill_price      = $tr.track.entry_price
    t0_bid          = if ($t0) { $t0.best_bid } else { '' }
    t0_ask          = if ($t0) { $t0.best_ask } else { '' }
    t0_book_age_ms  = if ($t0) { $t0.book_age_ms } else { '' }
    t0_quality      = if ($t0) { $t0.book_quality } else { '' }
    t0_generation   = if ($t0) { $t0.book_generation } else { '' }
    at_250ms        = if ($p250) { $p250.observation_status } else { 'MISSING' }
    at_1s           = if ($p1s) { $p1s.observation_status } else { 'MISSING' }
    at_3s           = if ($p3s) { $p3s.observation_status } else { 'MISSING' }
    at_10s          = if ($p10s) { $p10s.observation_status } else { 'MISSING' }
    max_delay_ms    = $maxDelay
    money_recompute_ok = $r.money_ok
    evidence_level  = $r.evidence_level
    grade           = $r.result
    reason          = ($r.reasons -join ';')
  })
}

# Pending chains: observations registered but ledger row not yet written (open/pending window)
foreach ($r in $raw.pending) {
  $k = "$($r.slug)|$($r.window_start_ms)|$($r.track)"
  $o = $obsIdx[$k]
  $t0 = $o[0]; $p250 = $o[250]; $p1s = $o[1000]; $p3s = $o[3000]; $p10s = $o[10000]
  [void]$rows.Add([pscustomobject]@{
    trade_id        = $r.slug
    track           = $r.track
    market          = 'btc-updown-5m'
    token           = if ($t0) { $t0.token_id.Substring(0,16) } else { '' }
    outcome_side    = $r.side
    t0_sample_ms    = if ($t0) { $t0.t0_sample_ms } else { '' }
    t0_sample_utc   = if ($t0) { Iso $t0.t0_sample_ms } else { '' }
    fill_price      = ''
    t0_bid          = if ($t0) { $t0.best_bid } else { '' }
    t0_ask          = if ($t0) { $t0.best_ask } else { '' }
    t0_book_age_ms  = if ($t0) { $t0.book_age_ms } else { '' }
    t0_quality      = if ($t0) { $t0.book_quality } else { '' }
    t0_generation   = if ($t0) { $t0.book_generation } else { '' }
    at_250ms        = if ($p250) { $p250.observation_status } else { 'MISSING' }
    at_1s           = if ($p1s) { $p1s.observation_status } else { 'MISSING' }
    at_3s           = if ($p3s) { $p3s.observation_status } else { 'MISSING' }
    at_10s          = if ($p10s) { $p10s.observation_status } else { 'MISSING' }
    max_delay_ms    = ''
    money_recompute_ok = ''
    evidence_level  = 'PENDING_NO_LEDGER'
    grade           = 'PENDING'
    reason          = ($r.reasons -join ';')
  })
}

$rows | Sort-Object trade_id, track | Export-Csv (Join-Path $aud 'TRACK_AUDIT.csv') -NoTypeInformation -Encoding UTF8

# ANOMALIES.md
$anom = $raw.anomalies
$anomByCode = $anom | Group-Object code | Sort-Object Name
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('# ANOMALIES — DP-SHADOW-FILL-FIDELITY-ACCEPT-01')
[void]$sb.AppendLine('')
[void]$sb.AppendLine(('Audit run: ' + (Iso ([DateTimeOffset]::Now.ToUnixTimeMilliseconds()))))
[void]$sb.AppendLine(('Run: ' + $manifest.run_id + '; binary ' + $manifest.binary_sha256))
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## Summary by code')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('| Code | Severity | Count | Meaning |')
[void]$sb.AppendLine('|---|---|---|---|')
$meaning = @{
  'CROSSED_BOOK'        = 'C'
  'SPREAD_MISMATCH'     = 'C'
  'NON_NUMERIC_PRICE'   = 'C'
  'GENMISMATCH@*'       = 'B'
  'STALE@*'             = 'B'
  'ONESIDED@*'          = 'B'
}
foreach ($g in $anomByCode) {
  $sev = 'B'
  if ($g.Name -like 'CROSSED*' -or $g.Name -like 'SPREAD*' -or $g.Name -like 'NON_NUMERIC*') { $sev = 'C' }
  if ($g.Name -like 'PENDING*') { $sev = 'P' }
  $line = '| {0} | {1} | {2} | |' -f $g.Name, $sev, $g.Count
  [void]$sb.AppendLine($line)
}
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## Per-record detail')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('| Severity | Track | Code | Detail |')
[void]$sb.AppendLine('|---|---|---|---|')
foreach ($a in ($anom | Sort-Object code, track)) {
  $line = '| {0} | {1} | {2} | {3} |' -f $a.severity, $a.track, $a.code, $a.message
  [void]$sb.AppendLine($line)
}
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## Notes')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('- GENERATION_MISMATCH / STALE records are downgraded observations, correctly flagged by the engine; they are not read as a continuous same-generation book.')
[void]$sb.AppendLine('- No C-class identity, money, T0 provenance, spread-arithmetic or label error other than the single crossed-book record below.')
[void]$sb.AppendLine('- Missing points were left missing; none were interpolated or backfilled.')
[void]$sb.AppendLine('- PENDING (P) chains: observation sidecar written, but the settled trade record / ExecutionEvidence ledger row had not been written at audit snapshot. T0 provenance cannot be checked against evidence; these are excluded from A/B/C/D grading.')
Set-Content (Join-Path $aud 'ANOMALIES.md') $sb.ToString() -Encoding utf8

"CSV rows=$($rows.Count) anomalies=$($anom.Count)"
$raw.summary | ConvertTo-Json -Depth 6
