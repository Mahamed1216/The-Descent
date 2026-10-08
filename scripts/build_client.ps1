<#
.SYNOPSIS
    Builds the game for players: Windows and Linux, each zipped, with checksums (decision 0061).

.DESCRIPTION
    Exports each preset in game/export_presets.cfg into exports/<version>/<platform>/, writes
    the server's address beside each build in override.cfg so it finds its server with nothing
    set by hand, zips each folder, and writes SHA256SUMS.txt beside the zips.

    The Linux folder is also what the beta host runs instance servers from (decision 0062):
    deploy/compose.yaml builds it into the host image.

    Needs Godot's export templates for this version, installed under
    %APPDATA%\Godot\export_templates\<version>.stable; docs/DEVELOPMENT.md says how.

.PARAMETER ApiUrl
    The server the build talks to, such as https://beta.example.com. Empty makes a build that
    plays offline, as the editor does.

.PARAMETER DebugBuild
    A debug build, for rehearsals: scripted players and pictures need OS.is_debug_build(). Never
    hand one to players.

.PARAMETER Platforms
    Which presets to export. Both by default.

.PARAMETER UserDir
    The folder a build with a server keeps its saves, settings and session in, under the user's
    application data: "The Descent Beta" by default, so a beta install never mixes with a
    development profile on the same machine. Empty keeps Godot's own folder for the project.

.EXAMPLE
    .\scripts\build_client.ps1 -ApiUrl https://beta.example.com
#>
param(
    [string]$ApiUrl = "",
    [switch]$DebugBuild,
    [string[]]$Platforms = @("Windows", "Linux"),
    [string]$UserDir = "The Descent Beta"
)

. "$PSScriptRoot\_common.ps1"

$godot = Resolve-GodotBinary
$project = Get-Content (Join-Path $GameDir "project.godot") -Raw
$found = [regex]::Match($project, '(?m)^config/version="([0-9]+\.[0-9]+\.[0-9]+)"')
if (-not $found.Success) {
    throw "project.godot names no version (application/config/version)."
}
$version = $found.Groups[1].Value
$kind = if ($DebugBuild) { "debug" } else { "release" }

if ($ApiUrl -ne "" -and $ApiUrl -notmatch '^https?://[^\s"]+$') {
    throw "ApiUrl must be an http(s) address, got '$ApiUrl'."
}
if ($ApiUrl -like "http://*" -and $ApiUrl -notmatch '^http://(127\.0\.0\.1|localhost)(:|/|$)') {
    # A build for players talks to its server over https: the session travels in every request.
    throw "ApiUrl must be https for anything but this machine, got '$ApiUrl'."
}
if ($UserDir -ne "" -and $UserDir -notmatch '^[A-Za-z0-9 _-]{1,60}$') {
    throw "UserDir must be a plain folder name, got '$UserDir'."
}

# Godot names itself as 4.7.1.stable.official.<commit>, and keeps the templates for it in a folder
# named by the first four parts.
$engine = (& $godot --version 2>$null | Select-Object -First 1).Trim()
$engineVersion = ($engine -split '\.')[0..3] -join '.'
$templateDir = Join-Path $env:APPDATA "Godot\export_templates\$engineVersion"
if (-not (Test-Path $templateDir)) {
    throw "Godot's export templates for $engineVersion are not installed in $templateDir. See docs/DEVELOPMENT.md."
}

$outRoot = Join-Path $RepoRoot "exports\$version-$kind"
New-Item -ItemType Directory -Force -Path $outRoot | Out-Null
Write-Host "Godot   : $godot ($engine)"
Write-Host "Build   : $version, $kind"
Write-Host "Server  : $(if ($ApiUrl) { $ApiUrl } else { 'none (offline)' })"
Write-Host "Writing : $outRoot"
Write-Host ""

$names = @{ "Windows" = "TheDescent.exe"; "Linux" = "TheDescent.x86_64" }
$zips = @()
foreach ($platform in $Platforms) {
    if (-not $names.ContainsKey($platform)) {
        throw "No preset named '$platform'. Presets: $($names.Keys -join ', ')."
    }
    $folder = Join-Path $outRoot $platform.ToLower()
    if (Test-Path $folder) {
        Get-ChildItem -Path $folder -Force | Remove-Item -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $target = Join-Path $folder $names[$platform]

    Write-Host "exporting $platform..."
    $log = Join-Path $outRoot "export-$($platform.ToLower()).log"
    $ErrorActionPreference = "Continue"
    # The first export after a change prepares what it packs and has been seen to stop part way;
    # a second attempt finishes it.
    foreach ($attempt in 1, 2) {
        & $godot --headless --path $GameDir "--export-$kind" $platform $target *> $log
        if ($LASTEXITCODE -eq 0 -and (Test-Path ([IO.Path]::ChangeExtension($target, ".pck")))) {
            break
        }
        Write-Host "  attempt $attempt did not finish; trying again"
    }
    $ErrorActionPreference = "Stop"
    $pack = [IO.Path]::ChangeExtension($target, ".pck")
    if (-not (Test-Path $pack)) {
        throw "$platform did not export. See $log."
    }
    Get-ChildItem -Path $folder -Filter "*.tmp" | Remove-Item -Force

    if ($ApiUrl -ne "") {
        # Read by Godot at start, from beside the executable: the server's address, and nothing
        # secret, since anybody may point a game at any server they like; and the folder the
        # build keeps its own saves and session in.
        $override = ""
        if ($UserDir -ne "") {
            $override += "[application]`n`nconfig/use_custom_user_dir=true`n"
            $override += "config/custom_user_dir_name=`"$UserDir`"`n`n"
        }
        $override += "[descent]`n`nserver/api_url=`"$ApiUrl`"`n"
        [IO.File]::WriteAllText((Join-Path $folder "override.cfg"), $override)
    }

    $zip = Join-Path $outRoot "TheDescent-$version-$($platform.ToLower())$(if ($DebugBuild) { '-debug' }).zip"
    if (Test-Path $zip) { Remove-Item $zip -Force }
    Compress-Archive -Path (Join-Path $folder "*") -DestinationPath $zip
    $zips += $zip
    Write-Host "  $zip"
}

$sums = foreach ($zip in $zips) {
    $hash = (Get-FileHash -Algorithm SHA256 -Path $zip).Hash.ToLower()
    "$hash  $(Split-Path -Leaf $zip)"
}
[IO.File]::WriteAllLines((Join-Path $outRoot "SHA256SUMS.txt"), $sums)
Write-Host ""
Write-Host "Built $($zips.Count) zip(s) in $outRoot" -ForegroundColor Green
