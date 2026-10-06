<#
.SYNOPSIS
    Runs every capture tool into one folder, so the whole game can be looked at
    in one sitting.

.DESCRIPTION
    The art pass is judged in captures rather than in atlases: a tile is painted
    fully lit and only the lighting system says what it looks like in a room.
    Fourteen scenes cover the main menu and its panels, the floors, the darkness
    rules, the themed chambers, combat, the characters and their models in every
    pose, the items and the pack, the hub, the crucible, the Night Market, the
    organ bench, what the interface tells the player on the floor, and the floor
    drawn in 3D.

    Every one of them must run windowed. A headless Godot renders nothing, so a
    headless capture writes black PNGs and says it succeeded.

.PARAMETER OutputDir
    Where to write. Defaults to a dated folder under art_review.

.PARAMETER Seed
    The floor seed to capture. Fixed by default so two passes can be compared.

.PARAMETER Only
    Capture just one scene, by name: menu, floor, darkness, chambers, combat,
    characters, cast, items, hub, crucible, market, organ, interface, world3d.
#>
param(
    [string]$OutputDir,
    [int]$Seed = 1234,
    [string]$Only
)

. "$PSScriptRoot\_common.ps1"

$godot = Resolve-GodotBinary

if (-not $OutputDir) {
    $stamp = Get-Date -Format "yyyy-MM-dd"
    $OutputDir = Join-Path $RepoRoot "art_review\pass_$stamp"
}

# Ordered the way the game is: the menu it opens on, the floor you stand on, what
# hides it, the rooms it is made of, what lives there, what you carry, and where
# you go afterwards.
$scenes = [ordered]@{
    menu       = "res://tools/capture_menu.tscn"
    floor      = "res://tools/capture_floor.tscn"
    darkness   = "res://tools/capture_darkness.tscn"
    chambers   = "res://tools/capture_chambers.tscn"
    combat     = "res://tools/capture_combat.tscn"
    characters = "res://tools/capture_characters.tscn"
    cast       = "res://tools/capture_cast.tscn"
    items      = "res://tools/capture_items.tscn"
    hub        = "res://tools/capture_hub.tscn"
    crucible   = "res://tools/capture_crucible.tscn"
    market     = "res://tools/capture_market.tscn"
    organ      = "res://tools/capture_organ.tscn"
    interface  = "res://tools/capture_interface.tscn"
    world3d    = "res://tools/capture_world3d.tscn"
}

if ($Only) {
    if (-not $scenes.Contains($Only)) {
        throw "Unknown scene '$Only'. One of: $($scenes.Keys -join ', ')"
    }
    $scenes = [ordered]@{ $Only = $scenes[$Only] }
}

Write-Host "Godot   : $godot"
Write-Host "Writing : $OutputDir"
Write-Host "Seed    : $Seed"
Write-Host ""

$failed = @()
foreach ($name in $scenes.Keys) {
    $into = Join-Path $OutputDir $name
    New-Item -ItemType Directory -Force -Path $into | Out-Null

    $arguments = @("--path", $GameDir, $scenes[$name], "--", "--output-dir=$into")
    if ($name -eq "floor" -or $name -eq "interface" -or $name -eq "world3d") {
        $arguments += "--seed=$Seed"
    }

    Write-Host "capturing $name..."
    # A warning Godot prints on stderr is not a failure. Windows PowerShell turns every stderr
    # line from a program into an error, and with "Stop" in force one warning ended the whole
    # pass; what was written is what decides.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $godot @arguments 2>&1 | Out-Null
    $ErrorActionPreference = $previous

    $written = @(Get-ChildItem -Path $into -Filter "*.png" -ErrorAction SilentlyContinue)
    if ($written.Count -eq 0) {
        $failed += $name
        Write-Host "  nothing written" -ForegroundColor Red
    } else {
        Write-Host "  $($written.Count) image(s)"
    }
}

Write-Host ""
if ($failed.Count -gt 0) {
    Write-Host "No images from: $($failed -join ', ')" -ForegroundColor Red
    exit 1
}

$total = @(Get-ChildItem -Path $OutputDir -Filter "*.png" -Recurse).Count
Write-Host "$total image(s) in $OutputDir"
