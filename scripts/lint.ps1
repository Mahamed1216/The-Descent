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
# In batches: Windows refuses a command line past about 32,000 characters, and the project
# passed that at around 480 files.
$failed = 0
for ($start = 0; $start -lt $targets.Count; $start += 100) {
    $batch = @($targets[$start..([Math]::Min($start + 99, $targets.Count - 1))])
    & $gdlint @batch
    if ($LASTEXITCODE -ne 0) { $failed = $LASTEXITCODE }
}
exit $failed
