<#
.SYNOPSIS
  Upload one prepared batch to the Snowflake internal stage and load it into BANK_RAW.

.EXAMPLE
  .\scripts\upload_batch.ps1 -Batch 0
  .\scripts\upload_batch.ps1 -Batch 1 -SkipCopy      # upload only; let TASK_LOAD_RAW load it

.NOTES
  Needs the Snowflake CLI (`snow`) and a connection named "bank" in ~/.snowflake/config.toml
  using role BANK_LOADER (see README).
#>
param(
    [Parameter(Mandatory = $true)][int]$Batch,
    [string]$Connection = "bank",
    [switch]$SkipCopy
)
$ErrorActionPreference = "Stop"

$name = "batch_{0:D3}" -f $Batch
$dir = Join-Path $PSScriptRoot "..\data\batches\$name"
if (-not (Test-Path $dir)) { throw "Batch folder not found: $dir. Run scripts/prepare_batches.py first." }

Write-Host "Uploading $name to @BANK_RAW.BERKA.BERKA_STAGE/$name/ ..."
Get-ChildItem $dir -File -Filter *.csv | ForEach-Object {
    snow stage copy $_.FullName "@BANK_RAW.BERKA.BERKA_STAGE/$name/" --overwrite -c $Connection
    if ($LASTEXITCODE -ne 0) { throw "Upload failed for $($_.Name)" }
}

if (-not $SkipCopy) {
    Write-Host "Running COPY INTO for all raw tables ..."
    snow sql -q "CALL BANK_RAW.BERKA.SP_LOAD_RAW();" -c $Connection
    if ($LASTEXITCODE -ne 0) { throw "SP_LOAD_RAW failed" }
}
Write-Host "Done: $name"
