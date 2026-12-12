# E2E only: move the purchase date of a buyer's order 14 days back in the dedicated E2E database, so that its week's
# payment day has come (段階3). Usage: powershell -File e2e/backdate-order.ps1 -Order <order number>
# The rake task refuses to run against any database other than program_fitness_e2e.
param([Parameter(Mandatory = $true)][string]$Order)

$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$env:RAILS_ENV = 'test'
$env:DB_TEST_NAME = 'program_fitness_e2e'
Set-Location (Join-Path $PSScriptRoot '..\..\backend')
ruby bin/rails e2e:backdate_order "ORDER=$Order"
exit $LASTEXITCODE
