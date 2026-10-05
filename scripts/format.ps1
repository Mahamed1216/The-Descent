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

# In batches: Windows refuses a command line past about 32,000 characters, and the project
# passed that at around 480 files.
if ($Check) {
    Write-Host "Checking formatting of $($targets.Count) file(s)..."
} else {
    Write-Host "Formatting $($targets.Count) file(s)..."
}
$failed = 0
for ($start = 0; $start -lt $targets.Count; $start += 100) {
    $batch = @($targets[$start..([Math]::Min($start + 99, $targets.Count - 1))])
    if ($Check) {
        & $gdformat --check @batch
    } else {
        & $gdformat @batch
    }
    if ($LASTEXITCODE -ne 0) { $failed = $LASTEXITCODE }
}
exit $failed
