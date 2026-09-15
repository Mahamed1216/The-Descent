<#
.SYNOPSIS
    Runs the GdUnit4 test suites headlessly.

.DESCRIPTION
    This is the deterministic test command for The Descent. It runs the whole
    suite by default, or a single path when -Path is given.

    Tests must not depend on wall clock time, machine locale, frame rate or the
    global random generator. Seeded generation uses DeterministicRng so a
    failure here reproduces on any machine.

.EXAMPLE
    .\scripts\run_tests.ps1

.EXAMPLE
    .\scripts\run_tests.ps1 -Path res://tests/unit/deterministic_rng_test.gd
#>
param(
    [string]$Path = "res://tests",
    [switch]$Continue
)

. "$PSScriptRoot\_common.ps1"

$godot = Resolve-GodotBinary
Write-Host "Godot   : $godot"
Write-Host "Project : $GameDir"
Write-Host "Suite   : $Path"
Write-Host ""

if (-not (Test-Path $ReportsDir)) {
    New-Item -ItemType Directory -Path $ReportsDir | Out-Null
}

$gdunitArgs = @(
    "--path", $GameDir,
    "-s", "-d",
    # A high, unbound port makes Godot fail the debugger connection instead of
    # dropping into its interactive CLI debugger on a parse error. Godot 4.7
    # rejects port 0, so a real port number is used.
    "--remote-debug", "tcp://127.0.0.1:65534",
    "res://addons/gdUnit4/bin/GdUnitCmdTool.gd",
    "--add", $Path
)
if (-not $Continue) {
    $gdunitArgs += "--ignoreHeadlessMode"
}

# Godot writes progress and the intentional debugger-connection refusal to
# stderr. In Windows PowerShell that would become a terminating error under
# ErrorActionPreference Stop, so native output is allowed to flow through.
$ErrorActionPreference = "Continue"
& $godot @gdunitArgs
$testExit = $LASTEXITCODE

Write-Host ""
if ($testExit -eq 0) {
    Write-Host "Tests passed." -ForegroundColor Green
} else {
    Write-Host "Tests failed with exit code $testExit." -ForegroundColor Red
}
exit $testExit
