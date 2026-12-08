# E2E only: print the token of an operator's invitation link or password-reset link in the dedicated E2E database, so
# the checks can open the link without reading an email (test-environment emails are kept in memory, never sent).
# Usage: powershell -File e2e/invitation-token.ps1 -Email new@e2e.test [-Purpose password_reset]   → prints "TOKEN=..."
# The rake task refuses to run against any database other than program_fitness_e2e.
param(
  [Parameter(Mandatory = $true)][string]$Email,
  [ValidateSet('invitation', 'password_reset')][string]$Purpose = 'invitation'
)

$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$env:RAILS_ENV = 'test'
$env:DB_TEST_NAME = 'program_fitness_e2e'
Set-Location (Join-Path $PSScriptRoot '..\..\backend')
ruby bin/rails e2e:invitation_token "EMAIL=$Email" "PURPOSE=$Purpose"
exit $LASTEXITCODE
