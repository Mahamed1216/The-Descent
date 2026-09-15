<#
.SYNOPSIS
    Lints every GDScript file in the game project with gdtoolkit.
#>
param(
    [string]$Path
)

. "$PSScriptRoot\_common.ps1"

$toolkit = Resolve-GdToolkitDir
$gdlint = Join-Path $toolkit "gdlint.exe"

if (-not $Path) {
    # Third-party add-ons are linted by their own projects, not by ours.
    $targets = Get-ChildItem -Path (Join-Path $GameDir "src"), (Join-Path $GameDir "tests"), (Join-Path $GameDir "tools") `
        -Filter "*.gd" -Recurse -File | Select-Object -ExpandProperty FullName
} else {
    $targets = @($Path)
}

if (-not $targets) {
    Write-Host "No GDScript files found."
    exit 0
}

Write-Host "Linting $($targets.Count) file(s)..."
& $gdlint @targets
exit $LASTEXITCODE
