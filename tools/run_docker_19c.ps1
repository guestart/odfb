<#
.SYNOPSIS
  Run sql/01..09 inside the local Docker Oracle 19c container and save one
  complete SQLcl log per script under results/docker-19c/.

.DESCRIPTION
  - Source scripts sql/01_performance.sql .. sql/09_special_scenarios.sql are
    never modified.
  - The script generates temporary wrapped copies that add
      SET SERVEROUTPUT OFF  before each GATHER_PLAN_STATISTICS target SELECT
      SET SERVEROUTPUT ON   after the paired DBMS_XPLAN.DISPLAY_CURSOR
    so DBMS_OUTPUT polling does not overwrite the last SQL cursor.
  - It copies the runner and wrapped copies into the container, runs SQLcl
    in silent mode with NLS_LANG=AMERICAN_AMERICA.AL32UTF8, and copies the
    9 logs back.
  - Requires: Docker container running, a fresh 00_setup.sql execution, and
    demo26 already created. 01..09 mutate the schema and are not idempotent.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\tools\run_docker_19c.ps1

.EXAMPLE
  .\tools\run_docker_19c.ps1 -Container condescending_thompson -OutDir .\results\docker-19c
#>
[CmdletBinding()]
param(
  [string]$Container = 'condescending_thompson',
  [string]$OutDir,
  [switch]$KeepStaging
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $OutDir) { $OutDir = Join-Path $root 'results\docker-19c' }
$OutDir = [System.IO.Path]::GetFullPath($OutDir)

$utf8NoBom  = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
$utf8Relaxed = New-Object System.Text.UTF8Encoding($false, $false)

function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Warn3([string]$Message) { Write-Host "!!  $Message" -ForegroundColor Yellow }
function Fail([string]$Message) {
  Write-Host "XX  $Message" -ForegroundColor Red
  exit 1
}

# Script -> expected number of real-plan output sections (PLAN_TABLE_OUTPUT).
$scripts = @(
  @{ File = '01_performance.sql';          Pairs = 5 },
  @{ File = '02_scalability.sql';          Pairs = 3 },
  @{ File = '03_extensibility.sql';        Pairs = 1 },
  @{ File = '04_security.sql';             Pairs = 0 },
  @{ File = '05_availability.sql';         Pairs = 0 },
  @{ File = '06_portability.sql';          Pairs = 0 },
  @{ File = '07_diagnosability.sql';       Pairs = 0 },
  @{ File = '08_special_environments.sql'; Pairs = 2 },
  @{ File = '09_special_scenarios.sql';    Pairs = 4 }
)
$expectedTotalPairs = 15

# ---------- 0. Docker checks ----------
$docker = Get-Command docker -ErrorAction SilentlyContinue
if (-not $docker) { Fail 'docker CLI not found in PATH.' }

$state = (& docker inspect -f '{{.State.Running}}' $Container 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $state -ne 'true') {
  Fail "Docker container '$Container' is not running (or does not exist)."
}

$staging = Join-Path ([System.IO.Path]::GetTempPath()) ('oracle26-docker-' + [guid]::NewGuid().ToString('N'))
$wrapDir = Join-Path $staging '_wrapped_01_09'
New-Item -ItemType Directory -Force -Path $wrapDir | Out-Null

try {
  # ---------- 1. Generate wrapped copies without touching 01..09 sources ----------
  Write-Step 'Generating wrapped plan copies in staging (source 01..09 files are read-only)...'
  $totalPairs = 0
  foreach ($s in $scripts) {
    $src = Join-Path $root ('sql\' + $s.File)
    if (-not (Test-Path -LiteralPath $src)) { throw "Missing source script: $src" }
    $hashBefore = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash

    $text = [System.IO.File]::ReadAllText($src, $utf8Strict)
    if ($text.Contains("`r")) { throw "Unexpected CR line ending in $($s.File); wrapper expects LF-only UTF-8 sources." }
    $hasFinalNewline = $text.EndsWith("`n")
    $lines = $text.Split("`n")
    $lineCount = $lines.Length
    if ($hasFinalNewline) { $lineCount-- }

    $sb = New-Object System.Text.StringBuilder
    $inTarget = $false
    $inDisplay = $false
    $targets = 0
    $pairs = 0
    for ($i = 0; $i -lt $lineCount; $i++) {
      $line = $lines[$i]

      if (-not $inTarget -and $line -match '^\s*SELECT\s+/\*\+\s*GATHER_PLAN_STATISTICS\b') {
        [void]$sb.Append("SET SERVEROUTPUT OFF`n")
        $inTarget = $true
        $targets++
      }

      if ($inTarget -and (-not $inDisplay) -and $line -match 'DBMS_XPLAN\.DISPLAY_CURSOR') {
        $inDisplay = $true
      }

      $closeDisplay = $false
      if ($inDisplay -and ($line.TrimEnd() -match ';\s*$')) {
        $closeDisplay = $true
        $inDisplay = $false
      }

      $lineEndsFile = ($i -eq ($lineCount - 1)) -and (-not $hasFinalNewline)
      [void]$sb.Append($line)
      if ((-not $lineEndsFile) -or $closeDisplay) { [void]$sb.Append("`n") }
      if ($closeDisplay) {
        [void]$sb.Append("SET SERVEROUTPUT ON`n")
        $inTarget = $false
        $pairs++
      }
    }

    if ($inTarget -or $inDisplay) { throw "Unclosed plan wrapper state in $($s.File)." }
    if ($targets -ne $pairs) { throw "Unbalanced plan wrapper in $($s.File): targets=$targets pairs=$pairs." }
    if ($pairs -ne $s.Pairs) { throw "Plan-pair count changed in $($s.File): found $pairs, expected $($s.Pairs)." }

    $dst = Join-Path $wrapDir $s.File
    [System.IO.File]::WriteAllText($dst, $sb.ToString(), $utf8NoBom)

    $hashAfter = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash
    if ($hashBefore -ne $hashAfter) { throw "Source script was unexpectedly modified: $src" }
    if ($pairs -eq 0) {
      $dstHash = (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash
      if ($dstHash -ne $hashAfter) { throw "Unwrapped copy differs from source: $($s.File)" }
    }

    Write-Host ("    {0,-30} plan-pairs={1}" -f $s.File, $pairs)
    $totalPairs += $pairs
  }
  if ($totalPairs -ne $expectedTotalPairs) {
    throw "Unexpected total plan-pair count: $totalPairs (expected $expectedTotalPairs)."
  }

  # ---------- 2. Stage files in container ----------
  Write-Step "Staging wrapped copies in container '$Container'..."
  & docker exec -u 0 $Container rm -rf /home/oracle/sql/_wrapped_01_09 /home/oracle/results
  if ($LASTEXITCODE -ne 0) { throw 'Failed to clean container staging directories.' }
  & docker exec -u 0 $Container mkdir -p /home/oracle/sql/_wrapped_01_09
  if ($LASTEXITCODE -ne 0) { throw 'Failed to create /home/oracle/sql/_wrapped_01_09 in container.' }

  $wrapCpSource = ($wrapDir -replace '\\', '/') + '/.'
  & docker cp $wrapCpSource "${Container}:/home/oracle/sql/_wrapped_01_09"
  if ($LASTEXITCODE -ne 0) { throw 'Failed to copy wrapped scripts into container.' }

  & docker cp (Join-Path $root 'sql\run_01_09_spool.sql') "${Container}:/home/oracle/sql/run_01_09_spool.sql"
  if ($LASTEXITCODE -ne 0) { throw 'Failed to copy sql/run_01_09_spool.sql into container.' }

  & docker exec $Container bash -lc 'ls /home/oracle/sql/_wrapped_01_09/*.sql | wc -l'
  if ($LASTEXITCODE -ne 0) { throw 'Wrapped scripts are not visible in container.' }

  # ---------- 3. Run SQLcl runner ----------
  Write-Step "Running 01..09 via SQLcl in '$Container' (this may take a while)..."
  $sqlclCommand = 'NLS_LANG=AMERICAN_AMERICA.AL32UTF8 /opt/oracle/product/19c/dbhome_1/bin/sql -S /nolog @/home/oracle/sql/run_01_09_spool.sql'
  $oldEncoding = $null
  try { $oldEncoding = [Console]::OutputEncoding; [Console]::OutputEncoding = $utf8NoBom } catch {}
  $runOutput = & docker exec $Container bash -lc $sqlclCommand 2>&1
  $runExit = $LASTEXITCODE
  try { if ($oldEncoding -ne $null) { [Console]::OutputEncoding = $oldEncoding } } catch {}

  $consoleText = (($runOutput | ForEach-Object { $_.ToString() }) -join "`n")
  New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $OutDir '_sqlcl_console.log'), $consoleText, $utf8NoBom)
  if ($consoleText.Trim().Length -gt 0) { Write-Host $consoleText }
  if ($runExit -ne 0) { Write-Warn3 "SQLcl exited with code $runExit; logs will still be copied for inspection." }

  # ---------- 4. Copy logs back ----------
  Write-Step "Copying logs from container to $OutDir ..."
  foreach ($s in $scripts) {
    $logName = [System.IO.Path]::GetFileNameWithoutExtension($s.File) + '.log'
    $oldLog = Join-Path $OutDir $logName
    if (Test-Path -LiteralPath $oldLog) { Remove-Item -LiteralPath $oldLog -Force }
  }
  & docker cp "${Container}:/home/oracle/results/." $OutDir
  if ($LASTEXITCODE -ne 0) { throw 'Failed to copy /home/oracle/results from container.' }

  # ---------- 5. Verify logs ----------
  $summary = @()
  $allOk = ($runExit -eq 0)
  $totalPlansFound = 0
  foreach ($s in $scripts) {
    $logName = [System.IO.Path]::GetFileNameWithoutExtension($s.File) + '.log'
    $logPath = Join-Path $OutDir $logName
    if (-not (Test-Path -LiteralPath $logPath)) {
      $summary += [pscustomobject]@{ Script = $s.File; Log = $logName; Bytes = 0; Encoding = '?'; Plans = 0; Expected = $s.Pairs; A_Rows = 0; Starts = 0; Buffers = 0; Errors = '?'; Status = 'MISSING' }
      $allOk = $false
      continue
    }
    $encoding = 'utf-8'
    try {
      $logText = [System.IO.File]::ReadAllText($logPath, $utf8Strict)
    } catch {
      $logText = [System.IO.File]::ReadAllText($logPath, $utf8Relaxed)
      $encoding = 'utf-8-replace'
    }
    $plans   = ([regex]::Matches($logText, 'PLAN_TABLE_OUTPUT')).Count
    $aRows   = ([regex]::Matches($logText, 'A-Rows')).Count
    $starts  = ([regex]::Matches($logText, 'Starts')).Count
    $buffers = ([regex]::Matches($logText, 'Buffers')).Count
    $errors  = ([regex]::Matches($logText, '\b(?:ORA|PLS|SP2)-\d{4,5}\b')).Count
    $status = 'OK'
    if ($encoding -ne 'utf-8') { $status = 'INVALID_UTF8'; $allOk = $false }
    elseif ($plans -ne $s.Pairs) { $status = 'PLAN_COUNT_MISMATCH'; $allOk = $false }
    elseif ($s.Pairs -gt 0 -and ($aRows -lt $s.Pairs -or $starts -lt $s.Pairs -or $buffers -lt $s.Pairs)) { $status = 'PLAN_STATS_MISSING'; $allOk = $false }
    elseif ($logText -match 'cannot fetch plan') { $status = 'CANNOT_FETCH_PLAN'; $allOk = $false }
    $totalPlansFound += $plans
    $summary += [pscustomobject]@{
      Script   = $s.File
      Log      = $logName
      Bytes    = (Get-Item -LiteralPath $logPath).Length
      Encoding = $encoding
      Plans    = $plans
      Expected = $s.Pairs
      A_Rows   = $aRows
      Starts   = $starts
      Buffers  = $buffers
      Errors   = $errors
      Status   = $status
    }
  }

  Write-Host ''
  Write-Host '==================== Docker Oracle 19c 01..09 log summary ====================' -ForegroundColor Cyan
  $summary | Format-Table -AutoSize | Out-String | Write-Host
  Write-Host ("Total plan outputs: {0} (expected {1})" -f $totalPlansFound, $expectedTotalPairs)
  Write-Host "Log directory: $OutDir"
  Write-Host "SQLcl console log: $(Join-Path $OutDir '_sqlcl_console.log')"

  if ($allOk) {
    Write-Host "OK: all 9 logs are valid UTF-8 with expected real execution plans (A-Rows, Starts, Buffers present; no 'cannot fetch plan')." -ForegroundColor Green
  } else {
    Write-Host "FAILED: verification failed or SQLcl returned non-zero; inspect the logs and _sqlcl_console.log." -ForegroundColor Red
    exit 3
  }
} finally {
  if ($KeepStaging) {
    Write-Host "Staging kept: $staging" -ForegroundColor Yellow
  } else {
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
  }
}
