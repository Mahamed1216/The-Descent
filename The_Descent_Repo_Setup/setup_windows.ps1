[CmdletBinding()]
param(
    [switch]$DownloadAll,
    [switch]$InstallCore,
    [switch]$InstallAI,
    [switch]$InstallMultiplayer,
    [switch]$InstallBlockchain,
    [switch]$Status
)

$ErrorActionPreference = "Stop"
$SetupRoot = $PSScriptRoot
$ProjectRoot = Split-Path -Parent $SetupRoot
$RepoRoot = Join-Path $SetupRoot "repositories"
$GameRoot = Join-Path $ProjectRoot "game"
$AddonRoot = Join-Path $GameRoot "addons"
$ManifestPath = Join-Path $SetupRoot "repositories.json"

function Require-Command([string]$Name, [string]$Help) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Missing '$Name'. $Help"
    }
}

function Get-Manifest {
    return (Get-Content -Raw $ManifestPath | ConvertFrom-Json).repositories
}

function Get-Repo([string]$Name) {
    $item = Get-Manifest | Where-Object { $_.name -eq $Name }
    if (-not $item) { throw "Repository '$Name' is missing from repositories.json." }
    return $item
}

function Clone-Repo([string]$Name) {
    Require-Command "git" "Install Git for Windows from https://git-scm.com/download/win"
    New-Item -ItemType Directory -Force -Path $RepoRoot | Out-Null
    $repo = Get-Repo $Name
    $destination = Join-Path $RepoRoot $repo.name
    if (Test-Path $destination) {
        Write-Host "SKIP: $Name already exists at $destination"
        return $destination
    }
    Write-Host "CLONE: $($repo.url)"
    & git clone --depth 1 $repo.url $destination | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Git clone failed for $Name." }
    return $destination
}

function Copy-Addon([string]$Source, [string]$DestinationName) {
    if (-not (Test-Path $Source)) { throw "Expected add-on folder was not found: $Source" }
    New-Item -ItemType Directory -Force -Path $AddonRoot | Out-Null
    $destination = Join-Path $AddonRoot $DestinationName
    if (Test-Path $destination) {
        throw "Refusing to overwrite existing add-on: $destination"
    }
    Copy-Item -Recurse -Path $Source -Destination $destination
    Write-Host "INSTALLED: $DestinationName -> $destination"
}

function Copy-AllAddonFolders([string]$RepoPath) {
    $sourceRoot = Join-Path $RepoPath "addons"
    if (-not (Test-Path $sourceRoot)) { throw "No addons folder found in $RepoPath" }
    Get-ChildItem -Directory $sourceRoot | ForEach-Object {
        Copy-Addon $_.FullName $_.Name
    }
}

function Show-Status {
    Write-Host "Project root: $ProjectRoot"
    Write-Host "Repository cache: $RepoRoot"
    Write-Host "Godot add-ons: $AddonRoot"
    foreach ($repo in Get-Manifest) {
        $path = Join-Path $RepoRoot $repo.name
        $state = if (Test-Path $path) { "downloaded" } else { "not downloaded" }
        Write-Host ("{0,-28} {1,-16} {2}" -f $repo.name, $state, $repo.stage)
    }
}

if (-not ($DownloadAll -or $InstallCore -or $InstallAI -or $InstallMultiplayer -or $InstallBlockchain -or $Status)) {
    Write-Host "No option selected. Showing status. Read README_FIRST.md for commands."
    $Status = $true
}

if ($DownloadAll) {
    foreach ($repo in Get-Manifest) { Clone-Repo $repo.name | Out-Null }
    Write-Host "All repositories downloaded. They remain isolated in $RepoRoot"
}

if ($InstallCore) {
    $gdunit = Clone-Repo "gdUnit4"
    Copy-AllAddonFolders $gdunit

    Require-Command "py" "Install Python 3 and enable the Python launcher."
    $venv = Join-Path $SetupRoot ".venv"
    if (-not (Test-Path $venv)) { & py -3 -m venv $venv }
    $python = Join-Path $venv "Scripts\python.exe"
    & $python -m pip install --upgrade pip gdtoolkit
    if ($LASTEXITCODE -ne 0) { throw "gdtoolkit installation failed." }
    Write-Host "Core tools installed. Enable GdUnit4 inside Godot Project Settings > Plugins."
}

if ($InstallAI) {
    $beehave = Clone-Repo "beehave"
    Copy-AllAddonFolders $beehave
    Write-Host "AI add-on installed. Enable it in Godot only when behaviour trees are needed."
}

if ($InstallMultiplayer) {
    $netfox = Clone-Repo "netfox"
    Copy-AllAddonFolders $netfox
    $nakama = Clone-Repo "nakama-godot"
    Copy-AllAddonFolders $nakama
    Write-Host "Networking add-ons copied. Do not enable them until the offline vertical slice passes."
    Write-Host "Install Sentry from a release compatible with your Godot version; source is available through -DownloadAll."
}

if ($InstallBlockchain) {
    Require-Command "forge" "Install Foundry using its official Windows/WSL instructions first."
    $contracts = Join-Path $ProjectRoot "contracts"
    if (Test-Path (Join-Path $contracts "foundry.toml")) {
        Write-Host "SKIP: Foundry project already exists at $contracts"
    } else {
        if (Test-Path $contracts) { throw "Refusing to initialize into non-empty/unverified path: $contracts" }
        & forge init $contracts --no-git
        if ($LASTEXITCODE -ne 0) { throw "forge init failed." }
    }
    Push-Location $contracts
    try {
        if (-not (Test-Path (Join-Path $contracts "lib\openzeppelin-contracts"))) {
            & forge install OpenZeppelin/openzeppelin-contracts --no-git
            if ($LASTEXITCODE -ne 0) { throw "OpenZeppelin installation failed." }
        }
    } finally { Pop-Location }
    Write-Host "Contract workspace created. Do not deploy until Robinhood chain settings and security review are complete."
    Write-Host "Install viem separately in the future TypeScript settlement service: npm install viem"
}

if ($Status) { Show-Status }
