param(
  [string]$ServerUrl = "",
  [string]$Token = "",
  [string]$WatchDir = "",
  [int]$IntervalSec = 10
)

$ErrorActionPreference = "Stop"
$ExpDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$CfgPath = Join-Path $ExpDir "push_live_config.json"
$StateDir = Join-Path $ExpDir "temp"
$StatePath = Join-Path $StateDir "live_push_state.json"

if (-not (Test-Path $StateDir)) { New-Item -ItemType Directory -Force -Path $StateDir | Out-Null }

# Load or prompt for config (kept local, git-ignored)
if ((Test-Path $CfgPath) -and (-not $ServerUrl -or -not $Token)) {
  $cfg = Get-Content $CfgPath -Raw | ConvertFrom-Json
  if (-not $ServerUrl) { $ServerUrl = $cfg.serverUrl }
  if (-not $Token)     { $Token     = $cfg.token }
  if (-not $WatchDir -and $cfg.watchDir) { $WatchDir = $cfg.watchDir }
}
if (-not $WatchDir) {
  $cand1 = Join-Path $ExpDir "..\Files\EA_Logs\LIVE"
  $cand2 = Join-Path $ExpDir "..\..\Files\EA_Logs\LIVE"
  if (Test-Path $cand1) { $WatchDir = $cand1 }
  elseif (Test-Path $cand2) { $WatchDir = $cand2 }
  else { $WatchDir = $cand1 }
}
if (-not $ServerUrl -or ($ServerUrl -notmatch '^https?://')) {
  $ServerUrl = "http://192.168.1.117:1235"
  $Token = ""
  @{ serverUrl = $ServerUrl; watchDir = $WatchDir } | ConvertTo-Json | Set-Content -Path $CfgPath -Encoding UTF8
  Write-Host "Reset config to $ServerUrl (no token)." -ForegroundColor Cyan
}

$ServerUrl = $ServerUrl.TrimEnd("/")
if (-not (Test-Path $CfgPath)) {
  @{ serverUrl = $ServerUrl; watchDir = $WatchDir } | ConvertTo-Json | Set-Content -Path $CfgPath -Encoding UTF8
  Write-Host "Saved config to $CfgPath (git-ignored)." -ForegroundColor Cyan
}

$state = @{}
$stateTime = @{}
if (Test-Path $StatePath) {
  try {
    $rawState = Get-Content $StatePath -Raw | ConvertFrom-Json
    foreach ($p in $rawState.PSObject.Properties) { $state[$p.Name] = [long]$p.Value }
  } catch { $state = @{} }
}

function Save-PushState {
  $state | ConvertTo-Json | Set-Content -Path $StatePath -Encoding UTF8
}

function Send-LogChunk([string]$fileName, [string]$mode, [byte[]]$bytes, [long]$offset) {
  $body = @{
    filename      = $fileName
    mode          = $mode
    offset        = $offset
    contentBase64 = [Convert]::ToBase64String($bytes)
  } | ConvertTo-Json -Compress
  $headers = @{}
  if ($Token) { $headers["X-Log-Token"] = $Token }
  return Invoke-RestMethod -Uri "$ServerUrl/api/ingest/live-log" -Method Post -Headers $headers -ContentType "application/json" -Body $body -TimeoutSec 15
}

Write-Host "=== Live EA Log Pusher ===" -ForegroundColor Green
Write-Host "Watching: $WatchDir"
Write-Host "Target:   $ServerUrl/api/ingest/live-log"
Write-Host "Interval: ${IntervalSec}s (Ctrl+C to stop)"
Write-Host ""

$chunkMax = 2 * 1024 * 1024 # 2 MB per POST chunk

while ($true) {
  try {
    if (-not (Test-Path $WatchDir)) {
      Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Waiting for folder: $WatchDir" -ForegroundColor Yellow
      Start-Sleep -Seconds $IntervalSec
      continue
    }

    $files = Get-ChildItem -Path $WatchDir -File | Where-Object {
      $_.Name -match '^(LIVE|DEMO)_[A-Za-z0-9._-]{1,120}\.(log|csv|txt)$'
    } | Sort-Object LastWriteTime

    $sentAny = $false
    foreach ($f in $files) {
      $fileUpdated = $false
      $name = $f.Name
      $len = [long]$f.Length
      $mtime = [long]$f.LastWriteTimeUtc.Ticks
      $isLiveSnap = ($name -match '_LiveOrders\.csv$')
      $prevOff = if ($state.ContainsKey($name)) { [long]$state[$name] } else { -1 }
      $prevMtime = if ($stateTime.ContainsKey($name)) { [long]$stateTime[$name] } else { -1 }

      if ($isLiveSnap) {
        if ($mtime -eq $prevMtime) { continue }
      } elseif ($len -eq $prevOff) {
        continue
      }

      # Read safely even while MT4 holds the file open for writing
      $fs = [System.IO.File]::Open($f.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
      try {
        $sendMode = "append"
        $startOff = $prevOff
        if ($isLiveSnap -or $prevOff -lt 0 -or $len -lt $prevOff) {
          $sendMode = "replace"
          $startOff = 0
        }
        $fs.Seek($startOff, [System.IO.SeekOrigin]::Begin) | Out-Null
        $remaining = $len - $startOff
        $first = $true
        $curOff = $startOff
        while ($remaining -gt 0 -or ($first -and $sendMode -eq "replace" -and $len -eq 0)) {
          $toRead = [int][Math]::Min($remaining, $chunkMax)
          $buf = New-Object byte[] $toRead
          if ($toRead -gt 0) {
            $n = $fs.Read($buf, 0, $toRead)
            if ($n -le 0) { break }
            if ($n -lt $toRead) {
              $trim = New-Object byte[] $n
              [Array]::Copy($buf, 0, $trim, 0, $n)
              $buf = $trim
            }
          }
          $useMode = if ($first -and $sendMode -eq "replace") { "replace" } else { "append" }
          try {
            $resp = Send-LogChunk -fileName $name -mode $useMode -bytes $buf -offset $curOff
          } catch {
            # If server offset drifted (409), reset to full replace next cycle
            if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 409) {
              $state[$name] = -1
              Save-PushState
              Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Offset mismatch for $name -> will re-sync full file" -ForegroundColor Yellow
              break
            }
            throw
          }
          $curOff += $buf.Length
          $remaining -= $buf.Length
          $state[$name] = [long]$resp.serverSize
          $first = $false
          $fileUpdated = $true
          $sentAny = $true
          if ($len -eq 0) { break }
        }
        if ($fileUpdated) {
          $stateTime[$name] = $mtime
          Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Pushed $name (total $($state[$name]) bytes)" -ForegroundColor Green
        }
      } finally {
        $fs.Close()
      }
    }
    if ($sentAny) {
      Save-PushState
    } else {
      # Keep Viewer PC's green indicator alive even when logs didn't grow
      try {
        $hbHeaders = @{}
        if ($Token) { $hbHeaders["X-Log-Token"] = $Token }
        Invoke-RestMethod -Uri "$ServerUrl/api/ingest/heartbeat" -Method Post -Headers $hbHeaders -ContentType "application/json" -Body "{}" -TimeoutSec 10 | Out-Null
      } catch {
        # Ignore 404 from older server versions
        if (-not ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404)) { throw }
      }
    }
  } catch {
    Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Push error: $($_.Exception.Message) (retrying in ${IntervalSec}s)" -ForegroundColor Red
  }
  Start-Sleep -Seconds $IntervalSec
}
