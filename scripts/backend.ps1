<#
.SYNOPSIS
    Runs the game-api backend's checks, the way run_tests.ps1 does for the game.

.DESCRIPTION
    The backend is a TypeScript service in services/game-api. It needs a real
    PostgreSQL and a real Redis to test against, because a good half of what
    makes it trustworthy is enforced by the database rather than by the code,
    and a fake would wave all of it through.

    -Up starts those in Docker and waits for them to be healthy. They stay up
    afterwards; -Down stops them again.

.PARAMETER Up
    Start PostgreSQL and Redis first, and wait until they are ready.

.PARAMETER Down
    Stop them and leave. Nothing else runs.

.PARAMETER Check
    CI mode: typecheck, format check, then tests. Fails instead of rewriting.

.PARAMETER Install
    Run npm install before anything else. Needed on a fresh checkout.

.EXAMPLE
    .\scripts\backend.ps1 -Up -Install
    .\scripts\backend.ps1
    .\scripts\backend.ps1 -Check
    .\scripts\backend.ps1 -Down
#>
param(
    [switch]$Up,
    [switch]$Down,
    [switch]$Check,
    [switch]$Install
)

. "$PSScriptRoot\_common.ps1"

$ApiDir = Join-Path $RepoRoot "services\game-api"
if (-not (Test-Path $ApiDir)) {
    throw "services\game-api is missing. Nothing to run."
}

$npm = (Get-Command npm -ErrorAction SilentlyContinue)
if (-not $npm) {
    throw "npm was not found. Install Node 22 or newer and put it on PATH."
}

Write-Host "Service : $ApiDir"
Write-Host "Node    : $((& node --version))"
Write-Host ""

Push-Location $ApiDir
try {
    if ($Down) {
        & docker compose down
        exit $LASTEXITCODE
    }

    if ($Up) {
        & docker compose up -d --wait
        if ($LASTEXITCODE -ne 0) {
            Write-Host "PostgreSQL and Redis did not come up." -ForegroundColor Red
            exit $LASTEXITCODE
        }
        Write-Host "PostgreSQL on 55432, Redis on 56379." -ForegroundColor Green
        Write-Host ""
    }

    if ($Install) {
        & npm install --no-fund --no-audit
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    # Godot writes to stderr on a good run and so does npm; without this,
    # Windows PowerShell turns ordinary progress output into a terminating
    # error. run_tests.ps1 does the same thing for the same reason.
    $ErrorActionPreference = "Continue"

    & npm run typecheck
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Typecheck failed." -ForegroundColor Red
        exit $LASTEXITCODE
    }

    if ($Check) {
        & npm run format:check
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Formatting is not clean. Run npm run format." -ForegroundColor Red
            exit $LASTEXITCODE
        }
    }

    & npm test
    $code = $LASTEXITCODE
    if ($code -eq 0) {
        Write-Host ""
        Write-Host "Backend checks passed." -ForegroundColor Green
    }
    else {
        Write-Host ""
        Write-Host "Backend checks failed with exit code $code." -ForegroundColor Red
    }
    exit $code
}
finally {
    Pop-Location
}
