# E2E only: print the token of a user's email-change confirmation link in the dedicated E2E database (emails are never
# sent in the test environment). Usage: powershell -File e2e/email-change-token.ps1 -Email user@e2e.test → "TOKEN=..."
# The rake task refuses to run against any database other than program_fitness_e2e.
param([Parameter(Mandatory = $true)][string]$Email)

$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$env:RAILS_ENV = 'test'
$env:DB_TEST_NAME = 'program_fitness_e2e'
Set-Location (Join-Path $PSScriptRoot '..\..\backend')
ruby bin/rails e2e:email_change_token "EMAIL=$Email"
exit $LASTEXITCODE
