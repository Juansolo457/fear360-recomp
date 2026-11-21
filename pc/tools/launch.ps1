# Starts PC F.E.A.R. with our game DLLs without changing the game folder.
#
# The engine reads its archives from an archive list (-archcfg); later entries override earlier
# ones, and a folder entry serves loose files. This writes build/pc/fearpc.archcfg listing the
# game's own archives by absolute path, then build/pc/overlay, which holds the DLLs built by
# pc/tools/build.ps1. Saves and settings go to user_dir (-userdirectory), not the user profile.
#
# Paths come from private/pc.toml (game_dir, user_dir).
param(
    [switch]$Retail,          # run the game's own DLLs (same archive list, no overlay)
    [string[]]$Extra = @(),   # more engine arguments, e.g. '+windowed','1'
    [switch]$Wait
)
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$cfgFile = Join-Path $repo 'private\pc.toml'
if (-not (Test-Path $cfgFile)) { throw "Missing $cfgFile (game_dir, user_dir)." }
$cfg = @{}
foreach ($line in Get-Content $cfgFile) {
    if ($line -match "^\s*(\w+)\s*=\s*'([^']*)'") { $cfg[$Matches[1]] = $Matches[2] }
}
$game = $cfg.game_dir; $user = $cfg.user_dir
if (-not (Test-Path (Join-Path $game 'FEAR.exe'))) { throw "No FEAR.exe in game_dir $game." }
New-Item -ItemType Directory -Force $user | Out-Null

$out = Join-Path $repo 'build\pc'
$overlay = Join-Path $out 'overlay'
New-Item -ItemType Directory -Force $overlay | Out-Null
Get-ChildItem $overlay -File | Remove-Item
$lines = @(Get-Content (Join-Path $game 'Default.archcfg') | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith(';') } |
    ForEach-Object { Join-Path $game $_.Trim() })
if (-not $Retail) {
    foreach ($n in 'GameClient.dll', 'GameServer.dll', 'ClientFx.fxd') {
        $built = Join-Path $out "game\$n"
        if (-not (Test-Path $built)) { throw "Missing $built. Run pc/tools/build.ps1." }
        Copy-Item $built $overlay
    }
    # Loose files the DLLs read, at their resource paths (the button picture for prompts).
    $interface = Join-Path $out 'game\Interface'
    if (-not (Test-Path $interface)) { throw "Missing $interface. Run pc/tools/build.ps1." }
    Copy-Item -Recurse -Force $interface $overlay
    # The Instant Action maps, if pc/tools/convert_ia.py has made them (build/pc/ia). They are
    # converted from the player's own 360 files; without them the menu entry stays hidden.
    $maps = Join-Path $out 'ia\Worlds\Release'
    $mapsTo = Join-Path $overlay 'Worlds\Release'
    if (Test-Path $mapsTo) { Remove-Item -Recurse -Force (Join-Path $overlay 'Worlds') }
    if (Test-Path $maps) {
        New-Item -ItemType Directory -Force $mapsTo | Out-Null
        Copy-Item (Join-Path $maps '*.World00p') $mapsTo
    }
    $lines += $overlay
}
$archcfg = Join-Path $out 'fearpc.archcfg'
# The engine reads the list with the system's ANSI code page: write it in that, and stop on a
# path it can't hold rather than write a broken one.
$ansi = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.ANSICodePage,
    [Text.EncoderFallback]::ExceptionFallback, [Text.DecoderFallback]::ExceptionFallback)
try { $bytes = $ansi.GetBytes(($lines -join "`r`n") + "`r`n") }
catch { throw "A path in the archive list has characters the system's code page ($($ansi.WebName)) can't hold: move the checkout or the game to a plainer path." }
[IO.File]::WriteAllBytes($archcfg, $bytes)

$args = @('-archcfg', "`"$archcfg`"", '-userdirectory', "`"$user`"") + $Extra
Write-Host "FEAR.exe $($args -join ' ')"
$p = Start-Process -FilePath (Join-Path $game 'FEAR.exe') -WorkingDirectory $game -ArgumentList $args -PassThru
if ($Wait) { $p.WaitForExit(); exit $p.ExitCode }
$p.Id
