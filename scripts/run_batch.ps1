<#
.SYNOPSIS
  Simulate one scheduled run: land the next quarterly extract, then run dbt.

.EXAMPLE
  .\scripts\run_batch.ps1 -Batch 1

.NOTES
  Load your environment first:  . .\scripts\set_env.ps1
#>
param(
    [Parameter(Mandatory = $true)][int]$Batch,
    [string]$Connection = "bank"
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path "$PSScriptRoot\.."

& "$PSScriptRoot\upload_batch.ps1" -Batch $Batch -Connection $Connection

Push-Location (Join-Path $root "bank_dbt")
try {
    dbt source freshness
    # build = seeds + models + snapshots + tests, in dependency order
    dbt build --selector scheduled_build
    if ($LASTEXITCODE -ne 0) { throw "dbt build failed" }
}
finally { Pop-Location }
