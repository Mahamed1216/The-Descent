<#
.SYNOPSIS
    Formats GDScript with gdtoolkit.

.DESCRIPTION
    Run without arguments to rewrite files in place.
    Run with -Check to fail instead of rewriting, which is the CI mode.
#>
param(
    [switch]$Check
)

. "$PSScriptRoot\_common.ps1"

$toolkit = Resolve-GdToolkitDir
$gdformat = Join-Path $toolkit "gdformat.exe"

$targets = Get-ChildItem -Path (Join-Path $GameDir "src"), (Join-Path $GameDir "tests"), (Join-Path $GameDir "tools") `
    -Filter "*.gd" -Recurse -File | Select-Object -ExpandProperty FullName

if (-not $targets) {
    Write-Host "No GDScript files found."
    exit 0
}

if ($Check) {
    Write-Host "Checking formatting of $($targets.Count) file(s)..."
    & $gdformat --check @targets
} else {
    Write-Host "Formatting $($targets.Count) file(s)..."
    & $gdformat @targets
}
exit $LASTEXITCODE
