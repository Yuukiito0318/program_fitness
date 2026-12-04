# Starts Rails for the browser E2E checks (called by playwright.config.ts).
#
# - RAILS_ENV=test with the dedicated database program_fitness_e2e (DB_TEST_NAME). The development database and
#   the unit-test database (program_fitness_test) are never touched.
# - The database is dropped, recreated and seeded on every run (rails e2e:seed refuses any other database).
# - Port 3100, so the normal development server (3000) keeps running.
# - Mail: the test environment uses delivery_method :test (kept in memory, never sent). SMTP settings in
#   backend/.env are only used by the development environment; SMTP_ADDRESS is also cleared here.
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$env:RAILS_ENV = 'test'
$env:DB_TEST_NAME = 'program_fitness_e2e'
$env:SMTP_ADDRESS = ''

Set-Location (Join-Path $PSScriptRoot '..\..\backend')
ruby bin/rails db:drop db:create db:schema:load e2e:seed
if ($LASTEXITCODE -ne 0) { Write-Error 'E2E database setup failed'; exit 1 }

Remove-Item tmp\pids\e2e-server.pid -ErrorAction SilentlyContinue
ruby bin/rails server -p 3100 -P tmp/pids/e2e-server.pid
