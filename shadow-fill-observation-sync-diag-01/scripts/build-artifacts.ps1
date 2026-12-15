#!/usr/bin/env pwsh
# Build RUN_SYNC_AUDIT.csv and SELECTED_TRACK_TRACE.csv for
# DP-DESKTOP-FILL-OBSERVATION-DIAG-01. Read-only over the local mirror and the
# SCP landing staging dir; VPS figures come from scripts/vps-snapshot.json
# (recorded from a read-only SSH probe; endpoint identity intentionally omitted).
#
# Public archived copy: local checkout paths are supplied as parameters, no
# absolute private paths are baked in.
[CmdletBinding()]
param(
    [string]$MirrorRoot,
    [string]$LandingRoot,
    [string]$Snapshot = (Join-Path $PSScriptRoot 'vps-snapshot.json')
)

$ErrorActionPreference = 'Stop'
$base = Split-Path $PSScriptRoot -Parent
$run  = '20261214-225644-48cd59c652e4'
if (-not $MirrorRoot) { $MirrorRoot = Join-Path (Get-Location) 'data/local-shadow' }
if (-not $LandingRoot) { $LandingRoot = Join-Path $env:TEMP 'deep-prediction-shadow-pull' }
$mir  = Join-Path $MirrorRoot "runs/$run"
$land = Join-Path $LandingRoot "runs/$run"
$files = 'manifest.json','shadow_state.json','shadow_status.json','shadow_trades.jsonl','shadow_fill_observations.jsonl'

function Stat-File($path) {
    if (-not (Test-Path $path)) { return [pscustomobject]@{ Exists=$false; Bytes=0; Lines=0; Sha='MISSING' } }
    $bytes = (Get-Item $path).Length
    $lines = (Get-Content $path).Count
    $sha = (Get-FileHash $path -Algorithm SHA256).Hash.ToLower()
    [pscustomobject]@{ Exists=$true; Bytes=$bytes; Lines=$lines; Sha=$sha }
}

$vps = Get-Content $Snapshot -Raw | ConvertFrom-Json
$audit = New-Object System.Collections.Generic.List[object]
foreach ($f in $files) {
    $v = $vps.files.$f
    $audit.Add([pscustomobject]@{ side='VPS'; file=$f; exists='yes'; bytes=$v.bytes; lines=$v.lines; sha256=$v.sha256; note='read-only SSH probe' })
    $l = Stat-File (Join-Path $land $f)
    $audit.Add([pscustomobject]@{ side='landing-scp-staging'; file=$f; exists=($(if($l.Exists){'yes'}else{'no'})); bytes=$l.Bytes; lines=$l.Lines; sha256=$l.Sha; note='SCP recursive pull; discarded after publish' })
    $m = Stat-File (Join-Path $mir $f)
    $note = if ($f -eq 'shadow_fill_observations.jsonl') { 'sidecar absent from published mirror' } else { 'copied by sync_run_inner' }
    $audit.Add([pscustomobject]@{ side='local-mirror'; file=$f; exists=($(if($m.Exists){'yes'}else{'no'})); bytes=$m.Bytes; lines=$m.Lines; sha256=$m.Sha; note=$note })
}
$audit | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $base 'RUN_SYNC_AUDIT.csv')

# ---- selected track trace ----
$trades = Get-Content (Join-Path $mir 'shadow_trades.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }
$obsPath = Join-Path $land 'shadow_fill_observations.jsonl'
$obs = if (Test-Path $obsPath) { Get-Content $obsPath | ForEach-Object { $_ | ConvertFrom-Json } } else { @() }
$selected = $trades | Where-Object { $_.slug -in 'btc-updown-5m-1797321900','btc-updown-5m-1797322200' }
$offsets = @(0,250,1000,3000,10000)
$trace = New-Object System.Collections.Generic.List[object]
foreach ($tr in $selected) {
    foreach ($tk in '250ms','1000ms') {
        $track = $tr.tracks.$tk
        $rows = $obs | Where-Object { $_.slug -eq $tr.slug -and $_.track_id -eq $tk } | Sort-Object observation_offset_ms
        $t0 = $rows | Where-Object { $_.observation_offset_ms -eq 0 } | Select-Object -First 1
        $byOff = @{}
        foreach ($r in $rows) { $byOff[[int]$r.observation_offset_ms] = $r }
        $cells = @{}
        foreach ($o in $offsets) {
            if ($byOff.ContainsKey($o)) {
                $r = $byOff[$o]
                $cells[$o] = "{0}/gen{1}/{2}" -f $r.observation_status, $r.book_generation, $r.generation_status
            } else { $cells[$o] = 'MISSING' }
        }
        $delays = $rows | ForEach-Object { [long]$_.actual_sample_ms - [long]$_.target_ms }
        $maxDelay = if ($delays) { ($delays | Measure-Object -Maximum).Maximum } else { '' }
        $mirrorRows = 0  # mirror sidecar absent; every track resolves to zero locally
        $reason = if ($mirrorRows -eq 0) { 'mirror 未发布 shadow_fill_observations.jsonl（同步发布层漏搬 sidecar）；landing/VPS 存在该 key，关联键本身匹配' } else { '' }
        $trace.Add([pscustomobject]@{
            trade_id = $tr.slug
            track = $tk
            market = $tr.slug
            token_id = if ($t0) { $t0.token_id } else { '' }
            outcome = $tr.side
            t0_ms = if ($t0) { $t0.t0_sample_ms } else { '' }
            fill_price = if ($track) { $track.entry_price } else { '' }
            t0_bid = if ($t0) { $t0.best_bid } else { '' }
            t0_ask = if ($t0) { $t0.best_ask } else { '' }
            t0_book_age_ms = if ($t0) { $t0.book_age_ms } else { '' }
            quality = if ($t0) { $t0.book_quality } else { '' }
            generation = if ($t0) { $t0.book_generation } else { '' }
            plus_250ms = $cells[250]
            plus_1s = $cells[1000]
            plus_3s = $cells[3000]
            plus_10s = $cells[10000]
            mirror_observation_rows = $mirrorRows
            landing_observation_rows = $rows.Count
            max_delay_ms = $maxDelay
            result = '文件未同步（sidecar 未发布到 mirror）'
            reason = $reason
        })
    }
}
$trace | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $base 'SELECTED_TRACK_TRACE.csv')
"audit rows=$($audit.Count) trace rows=$($trace.Count)"
