# Shared paths for The Descent developer scripts.
# Dot-source this from the other scripts: . "$PSScriptRoot\_common.ps1"

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$GameDir = Join-Path $RepoRoot "game"
$ReportsDir = Join-Path $RepoRoot "reports"

# Godot is resolved in this order:
#   1. the GODOT_BIN environment variable
#   2. the vendored build in tools/godot
#   3. godot on PATH
function Resolve-GodotBinary {
    if ($env:GODOT_BIN -and (Test-Path $env:GODOT_BIN)) {
        return $env:GODOT_BIN
    }

    $vendored = Get-ChildItem -Path (Join-Path $RepoRoot "tools\godot") `
        -Filter "Godot_v*_console.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($vendored) {
        return $vendored.FullName
    }

    $onPath = Get-Command godot -ErrorAction SilentlyContinue
    if ($onPath) {
        return $onPath.Source
    }

    throw "Godot was not found. Set GODOT_BIN, or place a build in tools\godot."
}

# The gdtoolkit virtual environment created by the repository setup pack.
function Resolve-GdToolkitDir {
    $venv = Join-Path $RepoRoot "The_Descent_Repo_Setup\.venv\Scripts"
    if (Test-Path (Join-Path $venv "gdlint.exe")) {
        return $venv
    }
    throw "gdtoolkit was not found. Run The_Descent_Repo_Setup\setup_windows.ps1 -InstallCore."
}
