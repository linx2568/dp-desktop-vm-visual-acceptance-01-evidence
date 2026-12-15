# Read-only audit for DP-SHADOW-FILL-FIDELITY-ACCEPT-01.
# Parses production shadow trades + observations; recomputes recorded money fields
# and checks the five-point observation chain. Writes raw JSON for review.

$ErrorActionPreference = 'Stop'
$aud = Split-Path -Parent $PSScriptRoot
$in = Join-Path $aud 'inputs'

$stake = [decimal]1.00
$shareDp = 6
$lateThresholdMs = 50
$maxStaleMs = 5000
$expectedOffsets = @(0, 250, 1000, 3000, 10000)

function Round6([decimal]$v) { [Math]::Round($v, $shareDp, [System.MidpointRounding]::ToEven) }
function ParseDec($s) {
  if ($null -eq $s) { return $null }
  if ($s -is [string] -and $s.Trim() -eq '') { return $null }
  $d = 0
  if ([decimal]::TryParse([string]$s, [ref]$d)) { return $d }
  return 'NaN'
}
function Dstr([decimal]$d) { $d.ToString([Globalization.CultureInfo]::InvariantCulture) }

$trades = Get-Content (Join-Path $in 'shadow_trades.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }
$obs    = Get-Content (Join-Path $in 'shadow_fill_observations.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }
$manifest = Get-Content (Join-Path $in 'manifest.json') -Raw | ConvertFrom-Json

# Index trades by slug|window
$tradeByKey = @{}
foreach ($t in $trades) {
  foreach ($tp in $t.tracks.PSObject.Properties) {
    $key = "$($t.slug)|$($t.window_start_ms)|$($tp.Name)"
    $tradeByKey[$key] = [pscustomobject]@{ trade = $t; track = $tp.Value; trackId = $tp.Name }
  }
}

# Group observations by slug|window|track
$obsByKey = @{}
foreach ($o in $obs) {
  $key = "$($o.slug)|$($o.window_start_ms)|$($o.track_id)"
  if (-not $obsByKey.ContainsKey($key)) { $obsByKey[$key] = New-Object System.Collections.ArrayList }
  [void]$obsByKey[$key].Add($o)
}

$trackRows = New-Object System.Collections.ArrayList
$anomalies = New-Object System.Collections.ArrayList

function AddAnom($sev, $track, $code, $msg) {
  [void]$anomalies.Add([pscustomobject]@{ severity = $sev; track = $track; code = $code; message = $msg })
}

foreach ($key in $tradeByKey.Keys) {
  $entry = $tradeByKey[$key]
  $t = $entry.trade; $tr = $entry.track; $tid = $entry.trackId
  $obsList = if ($obsByKey.ContainsKey($key)) { $obsByKey[$key] } else { @() }

  $row = [ordered]@{
    slug = $t.slug; window_start_ms = $t.window_start_ms; track = $tid
    side = $t.side; winner = $t.winner; settled = $t.settled
    trade_status = $tr.status; entry_price = $tr.entry_price
    gross_shares = $tr.gross_shares; net_shares = $tr.net_shares; notional = $tr.notional
    fee_usdc = $tr.fee_usdc; fee_rate = $t.fee_rate; net_pnl_usdc = $tr.net_pnl_usdc; won = $tr.won
    obs_count = $obsList.Count
    offsets = ($obsList | Sort-Object observation_offset_ms | ForEach-Object { $_.observation_offset_ms }) -join ','
    t0_present = $false; t0_match_evidence = $false; evidence_level = $null
    t0_bid = $null; t0_ask = $null; t0_age_ms = $null; t0_quality = $null; t0_generation = $null
    post_statuses = ''; post_delays_ms = @(); post_generations = @()
    identity_ok = $false; money_ok = $false; book_valid = $true; generation_consistent = $true
    late_points = 0; stale_points = 0; mismatch_points = 0; missing_points = 0
    max_delay_ms = $null; result = ''; reasons = @()
  }

  # --- identity: trade record exists, track filled ---
  if ($tr.status -ne 'filled') { AddAnom 'C' $key 'TRACK_NOT_FILLED' "track status=$($tr.status), expected filled for observation chain" }

  # --- evidence block ---
  $ev = $tr.evidence
  if ($null -eq $ev) {
    AddAnom 'D' $key 'NO_EVIDENCE' 'track has no ExecutionEvidence; T0 provenance cannot be proven'
  } else {
    $row.evidence_level = $ev.evidence_level
    $evActual = $ev.time.actual_sample_ms
    $evAsk = $ev.walk.observed_best_ask
    $evGen = $ev.book.book_generation
    $evFp = $ev.book.snapshot_fingerprint

    # --- observation chain ---
    $t0 = $obsList | Where-Object { $_.observation_offset_ms -eq 0 } | Select-Object -First 1
    if ($null -eq $t0) {
      AddAnom 'D' $key 'NO_T0_OBS' 'no T0 observation record for this track'
    } else {
      $row.t0_present = $true
      $row.t0_bid = $t0.best_bid; $row.t0_ask = $t0.best_ask
      $row.t0_age_ms = $t0.book_age_ms; $row.t0_quality = $t0.book_quality
      $row.t0_generation = $t0.book_generation
      # T0 sample instant must equal evidence actual_sample_ms
      if ($t0.t0_sample_ms -ne $evActual) {
        AddAnom 'C' $key 'T0_SAMPLE_MISMATCH' "t0_sample_ms=$($t0.t0_sample_ms) != evidence actual_sample_ms=$evActual"
      }
      # T0 ask must be the same book the walk consumed
      if ($null -ne $evAsk -and $t0.best_ask -ne $evAsk) {
        AddAnom 'C' $key 'T0_ASK_MISMATCH' "T0 ask=$($t0.best_ask) != evidence walk observed_best_ask=$evAsk"
      }
      # T0 generation must match evidence provenance generation
      if ($null -ne $evGen -and $t0.book_generation -ne $evGen) {
        AddAnom 'C' $key 'T0_GEN_MISMATCH' "T0 generation=$($t0.book_generation) != evidence book_generation=$evGen"
      }
      # token id must be the fingerprint prefix recorded in evidence
      if ($evFp -and -not $evFp.StartsWith($t0.token_id)) {
        AddAnom 'C' $key 'TOKEN_FINGERPRINT_MISMATCH' "token_id=$($t0.token_id) not a prefix of evidence fingerprint=$evFp"
      }
      if ($t0.side -ne $t.side) { AddAnom 'C' $key 'SIDE_MISMATCH' "obs side=$($t0.side) trade side=$($t.side)" }
      if ($t0.slug -ne $t.slug) { AddAnom 'C' $key 'SLUG_MISMATCH' }
      if ($t0.run_id -ne $manifest.run_id) { AddAnom 'C' $key 'RUN_ID_MISMATCH' "obs run_id=$($t0.run_id) manifest=$($manifest.run_id)" }
      $row.identity_ok = ($t0.side -eq $t.side -and $t0.slug -eq $t.slug -and $t0.run_id -eq $manifest.run_id)
      if ($null -ne $evAsk -and $t0.best_ask -eq $evAsk -and $null -ne $evGen -and $t0.book_generation -eq $evGen -and $t0.t0_sample_ms -eq $evActual) {
        $row.t0_match_evidence = $true
      }
    }

    # --- post points ---
    $post = $obsList | Where-Object { $_.observation_offset_ms -ne 0 } | Sort-Object observation_offset_ms
    $row.post_statuses = ($post | ForEach-Object { $_.observation_status }) -join '|'
    $t0Gen = if ($t0) { $t0.book_generation } else { $null }
    foreach ($p in $post) {
      $delay = $p.actual_sample_ms - $p.target_ms
      $row.post_delays_ms += $delay
      $row.post_generations += $p.book_generation
      # expected target = t0 + offset
      $expectedTarget = $p.t0_sample_ms + $p.observation_offset_ms
      if ($p.target_ms -ne $expectedTarget) {
        AddAnom 'C' $key 'TARGET_MISMATCH' "offset=$($p.observation_offset_ms) target_ms=$($p.target_ms) expected=$expectedTarget"
      }
      switch ($p.observation_status) {
        'LATE' { $row.late_points++ }
        'STALE' { $row.stale_points++; AddAnom 'B' $key "STALE@$($p.observation_offset_ms)" "stale book age=$($p.book_age_ms) quality=$($p.book_quality) reason=$($p.missing_reason)" }
        'GENERATION_MISMATCH' { $row.mismatch_points++; AddAnom 'B' $key "GENMISMATCH@$($p.observation_offset_ms)" "gen=$($p.book_generation) T0gen=$t0Gen reason=$($p.missing_reason)" }
        'BOOK_UNAVAILABLE' { $row.missing_points++; AddAnom 'B' $key "BOOK_UNAV@$($p.observation_offset_ms)" $p.missing_reason }
        'MARKET_CLOSED' { $row.missing_points++; AddAnom 'B' $key "MARKET_CLOSED@$($p.observation_offset_ms)" $p.missing_reason }
        'SHUTDOWN_BEFORE_SAMPLE' { $row.missing_points++; AddAnom 'B' $key "SHUTDOWN@$($p.observation_offset_ms)" $p.missing_reason }
      }
      # book validity when prices present (branch on raw presence first)
      $bidRaw = $p.best_bid; $askRaw = $p.best_ask
      $hasBid = ($null -ne $bidRaw -and [string]$bidRaw -ne ''); $hasAsk = ($null -ne $askRaw -and [string]$askRaw -ne '')
      $bid = ParseDec $bidRaw; $ask = ParseDec $askRaw
      $bs = ParseDec $p.best_bid_size; $as = ParseDec $p.best_ask_size
      $bidNum = ($bid -ne $null -and $bid -ne 'NaN'); $askNum = ($ask -ne $null -and $ask -ne 'NaN')
      if (($hasBid -and -not $hasAsk) -or ($hasAsk -and -not $hasBid)) {
        AddAnom 'B' $key "ONESIDED@$($p.observation_offset_ms)" "one-sided book at offset=$($p.observation_offset_ms) bid=$bidRaw ask=$askRaw status=$($p.observation_status)"
      } elseif ($hasBid -and $hasAsk) {
        if (-not $bidNum -or -not $askNum) { AddAnom 'C' $key 'NON_NUMERIC_PRICE' "offset=$($p.observation_offset_ms) bid=$bidRaw ask=$askRaw"; $row.book_valid = $false }
        else {
          if ($bid -gt $ask) { AddAnom 'C' $key 'CROSSED_BOOK' "offset=$($p.observation_offset_ms) bid=$bid > ask=$ask spread=$($p.spread)"; $row.book_valid = $false }
          if ($bs -ne $null -and $bs -ne 'NaN' -and $bs -lt 0) { AddAnom 'C' $key 'NEG_BID_SIZE' "offset=$($p.observation_offset_ms)"; $row.book_valid = $false }
          if ($as -ne $null -and $as -ne 'NaN' -and $as -lt 0) { AddAnom 'C' $key 'NEG_ASK_SIZE' "offset=$($p.observation_offset_ms)"; $row.book_valid = $false }
          $spread = [Math]::Round($ask - $bid, 6)
          $recSpread = ParseDec $p.spread
          if ($recSpread -ne $null -and $recSpread -ne 'NaN' -and [Math]::Abs($recSpread - $spread) -gt 0.000001) {
            AddAnom 'C' $key 'SPREAD_MISMATCH' "offset=$($p.observation_offset_ms) recorded=$($p.spread) recomputed=$spread"; $row.book_valid = $false
          }
        }
      }
      # generation consistency vs T0
      if ($null -ne $t0Gen -and $null -ne $p.book_generation -and $p.book_generation -ne $t0Gen) {
        if ($p.observation_status -ne 'GENERATION_MISMATCH') {
          AddAnom 'C' $key 'GEN_NOT_FLAGGED' "offset=$($p.observation_offset_ms) gen=$($p.book_generation) != T0 $t0Gen but status=$($p.observation_status)"
          $row.generation_consistent = $false
        }
      }
      # LATE label consistency
      $shouldLate = ($delay -gt $lateThresholdMs)
      if ($shouldLate -and $p.observation_status -eq 'CAPTURED') {
        AddAnom 'C' $key 'LATE_NOT_FLAGGED' "offset=$($p.observation_offset_ms) delay=${delay}ms > $lateThresholdMs but CAPTURED"
      }
      if (-not $shouldLate -and $p.observation_status -eq 'LATE') {
        AddAnom 'C' $key 'EARLY_LABELED_LATE' "offset=$($p.observation_offset_ms) delay=${delay}ms"
      }
    }
    if ($row.post_delays_ms.Count -gt 0) { $row.max_delay_ms = ($row.post_delays_ms | Measure-Object -Maximum).Maximum }
  }

  # --- money recomputation ---
  $rate = ParseDec $t.fee_rate
  $entry = ParseDec $tr.entry_price
  $grossRec = ParseDec $tr.gross_shares; $netRec = ParseDec $tr.net_shares; $notRec = ParseDec $tr.notional
  $feeRec = ParseDec $tr.fee_usdc
  if ($entry -ne $null -and $entry -ne 'NaN' -and $rate -ne $null -and $rate -ne 'NaN') {
    $grossCalc = Round6($stake / $entry)
    $feeShares = $grossCalc * $rate * ([decimal]1 - $entry)
    $netCalc = Round6($grossCalc - $feeShares)
    $rawNot = $grossCalc * $entry
    $notCalc = if ($rawNot -gt $stake) { $stake } else { [Math]::Round($rawNot, 6, [System.MidpointRounding]::ToEven) }
    $feeCalc = $grossCalc * $rate * $entry * ([decimal]1 - $entry)
    $tol = [decimal]0.000002
    $moneyOk = ($grossRec -ne $null -and [Math]::Abs($grossRec - $grossCalc) -le $tol) -and
               ($netRec -ne $null -and [Math]::Abs($netRec - $netCalc) -le $tol) -and
               ($notRec -ne $null -and [Math]::Abs($notRec - $notCalc) -le $tol) -and
               ($feeRec -ne $null -and [Math]::Abs($feeRec - $feeCalc) -le [decimal]0.0000001)
    $row.money_ok = $moneyOk
    if (-not $moneyOk) {
      AddAnom 'C' $key 'MONEY_MISMATCH' "gross rec=$grossRec calc=$grossCalc; net rec=$netRec calc=$netCalc; notional rec=$notRec calc=$notCalc; fee rec=$feeRec calc=$feeCalc"
    }
    # PnL recompute
    $pnlCalc = if ($tr.won -eq $true) { $netCalc - $notCalc } else { [decimal]0 - $notCalc }
    $pnlRec = ParseDec $tr.net_pnl_usdc
    if ($pnlRec -ne $null -and [Math]::Abs($pnlRec - $pnlCalc) -gt $tol) {
      AddAnom 'C' $key 'PNL_MISMATCH' "pnl rec=$pnlRec calc=$pnlCalc"
      $row.money_ok = $false
    }
  } else {
    AddAnom 'D' $key 'MONEY_UNPARSEABLE' "entry=$($tr.entry_price) rate=$($t.fee_rate)"
  }

  # --- completeness ---
  $missingOffsets = $expectedOffsets | Where-Object { $o = $_; -not ($obsList | Where-Object { $_.observation_offset_ms -eq $o }) }
  if ($missingOffsets) { AddAnom 'B' $key 'MISSING_OFFSETS' ("missing offsets: " + ($missingOffsets -join ',')) }

  # --- classification ---
  $sevCodes = $anomalies | Where-Object { $_.track -eq $key } | ForEach-Object { $_.code }
  $hasC = ($sevCodes | Where-Object { $_ -notmatch '^(STALE@|GENMISMATCH@|ONESIDED@|BOOK_UNAV@|MARKET_CLOSED@|SHUTDOWN@|MISSING_OFFSETS)' }).Count -gt 0
  $hasAnyAnom = ($sevCodes | Measure-Object).Count -gt 0
  if (-not $row.t0_match_evidence) { $row.result = 'D' }
  elseif ($hasC) { $row.result = 'C' }
  elseif ($hasAnyAnom) { $row.result = 'B' }
  else { $row.result = 'A' }
  $row.reasons = $sevCodes
  [void]$trackRows.Add([pscustomobject]$row)
}

# --- Orphan observation chains: observations registered but no ledger row yet ---
# (ledger row is written at settlement; a still-open/pending window can have a
#  matured observation chain without a TradeRecord/ExecutionEvidence). These are
#  graded PENDING, not A/B/C/D, and cannot have T0 provenance checked against evidence.
$pendingRows = New-Object System.Collections.ArrayList
foreach ($key in $obsByKey.Keys) {
  if ($tradeByKey.ContainsKey($key)) { continue }
  $olist = $obsByKey[$key]
  $o0 = $olist | Where-Object { $_.observation_offset_ms -eq 0 } | Select-Object -First 1
  $post = $olist | Where-Object { $_.observation_offset_ms -ne 0 }
  [void]$pendingRows.Add([pscustomobject][ordered]@{
    slug = ($olist[0].slug); window_start_ms = $olist[0].window_start_ms; track = $olist[0].track_id
    side = $olist[0].side; token = $olist[0].token_id
    obs_count = $olist.Count; t0_present = ($null -ne $o0)
    post_statuses = ($post | ForEach-Object { $_.observation_status }) -join '|'
    result = 'PENDING'; reasons = @('LEDGER_ROW_NOT_YET_WRITTEN')
  })
  AddAnom 'P' $key 'PENDING_LEDGER' "observation chain present but no settled trade record/evidence yet"
}

# Summary
$filledTracks = $trackRows.Count
$track250 = @($trackRows | Where-Object { $_.track -eq '250ms' })
$track1000 = @($trackRows | Where-Object { $_.track -eq '1000ms' })
$obsTotal = $obs.Count
$t0Valid = @($trackRows | Where-Object { $_.t0_match_evidence }).Count
$complete = @($trackRows | Where-Object { $_.obs_count -eq 5 }).Count
$partial = @($trackRows | Where-Object { $_.obs_count -lt 5 }).Count
$byResult = $trackRows | Group-Object result | ForEach-Object { [pscustomobject]@{ $_.Name = $_.Count } }
$summary = [ordered]@{
  run_id = $manifest.run_id
  manifest_binary_sha256 = $manifest.binary_sha256
  manifest_git_commit = $manifest.git_commit
  trades = $trades.Count
  filled_tracks = $filledTracks
  tracks_250ms = $track250.Count
  tracks_1000ms = $track1000.Count
  observation_total = $obsTotal
  t0_valid = $t0Valid
  complete_five_point_tracks = $complete
  partial_tracks = $partial
  generation_mismatch_points = @($obs | Where-Object { $_.observation_status -eq 'GENERATION_MISMATCH' }).Count
  late_points = @($obs | Where-Object { $_.observation_status -eq 'LATE' }).Count
  stale_points = @($obs | Where-Object { $_.observation_status -eq 'STALE' }).Count
  captured_points = @($obs | Where-Object { $_.observation_status -eq 'CAPTURED' }).Count
  missing_status_points = @($obs | Where-Object { $_.observation_status -in 'BOOK_UNAVAILABLE','MARKET_CLOSED','SHUTDOWN_BEFORE_SAMPLE' }).Count
  pending_chains = @($pendingRows.slug | Select-Object -Unique).Count
  pending_tracks = $pendingRows.Count
  pending_t0_present = @($pendingRows | Where-Object { $_.t0_present }).Count
  classification = $trackRows | Group-Object result | ForEach-Object { [pscustomobject]@{ grade = $_.Name; count = $_.Count } }
  by_track = [ordered]@{
    '250ms' = $track250 | Group-Object result | ForEach-Object { [pscustomobject]@{ grade = $_.Name; count = $_.Count } }
    '1000ms' = $track1000 | Group-Object result | ForEach-Object { [pscustomobject]@{ grade = $_.Name; count = $_.Count } }
  }
  max_delay_ms = ($trackRows | ForEach-Object { $_.max_delay_ms } | Measure-Object -Maximum).Maximum
}

$out = [pscustomobject]@{ summary = $summary; tracks = $trackRows; pending = $pendingRows; anomalies = $anomalies }
$out | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $aud 'audit_raw.json') -Encoding utf8
$summary | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $aud 'SUMMARY.json') -Encoding utf8
"tracks=$filledTracks pending=$($pendingRows.Count) obs=$obsTotal t0_valid=$t0Valid complete=$complete partial=$partial"
$summary.classification | Format-Table
"anomalies=$($anomalies.Count)"
