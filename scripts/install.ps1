# Player-facing build for the release kit ("Build Eggs of Steel.bat").
#
# The kit holds no game code. This script gets the RetroPorting toolchain
# (once), asks for YOUR Eggs of Steel disc image, then runs scripts\setup.ps1,
# which recompiles the game from that disc and builds it on this PC.
#
#   powershell -ExecutionPolicy Bypass -File scripts\install.ps1 [-Cue "C:\path\Eggs of Steel (USA).cue"]
#     -NoPause   do not wait for Enter at the end (unattended runs)
#     -Prepare   RecompLauncher's setup step (recomplauncher.json): no window,
#                no questions, "progress <0-1> <text>" lines, no shortcuts.
#                Exits at once with "progress 1 Already built" when this kit
#                was already built from the same disc image.
#
# Exit codes: 0 built, 1 failed, 3 the disc image is not the one this needs.
#
# Environment:
#   PSXRECOMP_TOOLCHAIN_DIR  use this toolchain instead of finding or downloading one
#   JOBS                     build parallelism (setup.ps1 picks one per 4 GB of RAM)
[CmdletBinding()]
param([string]$Cue, [switch]$NoPause, [switch]$Prepare)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # Invoke-WebRequest is very slow with the progress bar
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
if ($Prepare) {
    $NoPause = $true
    try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }   # the launcher reads UTF-8
}
$Play = Join-Path $Root "EggsOfSteel"
# Written last by a finished build, removed before a build starts, so a build
# that was cut short never looks finished.
$Stamp = Join-Path $Play "build-stamp.txt"

# Pinned toolchain: RetroPorting cmake-clang-v1, the version this release was
# built and tested with.
$TcVersion = "1.0.14"
$TcUrl = "https://github.com/RetroPortingToolKit/RetroPorting-Toolchains/releases/download/v$TcVersion/cmake-clang-v1-windows-x64.zip"
$TcSha256 = "28da9742385e7ff875b3d9311e8ed89dbdc84f27b6ecba2bc0d0acc11f6d2b4d"
$TcSize = 209497009

function Step([string]$m, [double]$at = -1) {
    if ($Prepare -and $at -ge 0) { [Console]::Out.WriteLine(("progress {0} {1}" -f $at.ToString([Globalization.CultureInfo]::InvariantCulture), $m)) }
    Write-Host "== $m ==" -ForegroundColor Cyan
}
function Fail([string]$m, [int]$code = 1) {
    Write-Host "install: $m" -ForegroundColor Red
    if (-not $NoPause) { Read-Host "Press Enter to close" | Out-Null }
    exit $code
}

Write-Host ""
Write-Host "Eggs of Steel Recompiled - build from your own disc" -ForegroundColor Yellow
Write-Host "This kit contains no game code or data. It needs your own Eggs of Steel (USA)"
Write-Host "disc image (.cue + .bin, or .chd) and builds the game on this PC (a few minutes)."
Write-Host ""

# --- file dates -----------------------------------------------------------
# A zip made in another time zone can unpack with dates in the future; CMake
# and Ninja then re-run configure forever ("Re-running CMake..."). Bring any
# such file back to now. Skips the downloaded toolchain and the build output.
Step "Checking the kit" 0.01
$now = Get-Date
$future = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -gt $now -and $_.FullName.Substring($Root.Length) -notmatch '^\\(toolchain|build-release|build-recompiler|EggsOfSteel)\\' })
foreach ($f in $future) { try { $f.LastWriteTime = $now } catch { } }
Write-Host "  $($future.Count) file(s) had future dates"

# --- disc (asked for first, so a finished build needs no download) -------
Step "Disc" 0.02
if (-not $Cue) {
    if ($Prepare) { Fail "no disc image given (-Cue)" }
    $remembered = Join-Path $Root "disc.cfg"
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "Choose your Eggs of Steel (USA) disc image (.cue or .chd)"
    $dlg.Filter = "Disc image (*.cue;*.chd)|*.cue;*.chd"
    if (Test-Path $remembered) {
        $prev = (Get-Content $remembered -TotalCount 1).Trim()
        if ($prev -and (Test-Path -LiteralPath $prev)) { $dlg.InitialDirectory = Split-Path -Parent $prev; $dlg.FileName = Split-Path -Leaf $prev }
    }
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { Fail "no disc image chosen" }
    $Cue = $dlg.FileName
}
if ($Cue -notmatch '\.(cue|chd)$') {
    if ($Prepare) { [Console]::Out.WriteLine("wrong-input game Pick the .cue file of your disc image (its .bin beside it), or a .chd.") }
    Fail "not a .cue or .chd: $Cue" 3
}
if (-not (Test-Path -LiteralPath $Cue -PathType Leaf)) {
    if ($Prepare) { [Console]::Out.WriteLine("wrong-input game That file is not there any more. Choose your .cue or .chd again.") }
    Fail "disc image not found: $Cue" 3
}
$Cue = (Resolve-Path -LiteralPath $Cue).Path
Write-Host "  $Cue"

# What this build is: the kit's own revisions (kit-version.txt) and the disc
# image it was made from. Same stamp and the game is there = already built.
$kitVersion = Join-Path $Root "kit-version.txt"
$want = $null
$cueItem = Get-Item -LiteralPath $Cue
if (Test-Path $kitVersion) { $want = ((Get-Content -LiteralPath $kitVersion) -join "`n") + "`ndisc " + $Cue + "`n" + $cueItem.Length + " " + $cueItem.LastWriteTimeUtc.Ticks }
if ($want -and (Test-Path $Stamp) -and (Test-Path (Join-Path $Play "Eggs_of_Steel.exe")) -and
    (((Get-Content -LiteralPath $Stamp) -join "`n") -eq $want)) {
    if ($Prepare) { [Console]::Out.WriteLine("progress 1 Already built") }
    Write-Host "Eggs of Steel is already built from this disc image with this kit." -ForegroundColor Green
    exit 0
}
if (Test-Path $Stamp) { Remove-Item -LiteralPath $Stamp -Force }

# --- toolchain ------------------------------------------------------------
Step "Build tools" 0.05
function Test-Toolchain([string]$d) { $d -and (Test-Path "$d\bin\cmake.exe") -and (Test-Path "$d\python\python.exe") }
$tc = $null
foreach ($cand in @($env:PSXRECOMP_TOOLCHAIN_DIR, (Join-Path $Root "toolchain"), "$env:USERPROFILE\retcomm-toolchain")) {
    if (Test-Toolchain $cand) { $tc = $cand; break }
}
if ($tc) {
    Write-Host "  using $tc"
} else {
    $tc = Join-Path $Root "toolchain"
    $zip = Join-Path $Root "toolchain-download.zip"
    Write-Host "  downloading cmake-clang-v1 $TcVersion ($([math]::Round($TcSize / 1MB)) MB)..."
    Write-Host "  from $TcUrl"
    try {
        # curl.exe ships with Windows 10 1803+ and shows progress; fall back to Invoke-WebRequest.
        if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
            & curl.exe -L --fail --retry 3 -o $zip $TcUrl
            if ($LASTEXITCODE -ne 0) { throw "curl exited $LASTEXITCODE" }
        } else {
            Invoke-WebRequest -Uri $TcUrl -OutFile $zip -UseBasicParsing
        }
    } catch { Fail "toolchain download failed: $_" }
    Write-Host "  checking SHA-256..."
    $h = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
    if ($h -ne $TcSha256) { Remove-Item $zip -Force; Fail "toolchain download is corrupt (SHA-256 $h). Run again." }
    Write-Host "  unpacking..."
    $tmp = Join-Path $Root "toolchain-unpack"
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
    Expand-Archive -LiteralPath $zip -DestinationPath $tmp
    # The zip holds either the toolchain itself or one top-level folder.
    $inner = $tmp
    $kids = @(Get-ChildItem $tmp)
    if ($kids.Count -eq 1 -and $kids[0].PSIsContainer) { $inner = $kids[0].FullName }
    if (Test-Path $tc) { Remove-Item -Recurse -Force $tc }
    Move-Item $inner $tc
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
    Remove-Item $zip -Force
    if (-not (Test-Toolchain $tc)) { Fail "toolchain unpacked to $tc but cmake.exe / python.exe are missing" }
    Write-Host "  installed to $tc"
}
$env:PSXRECOMP_TOOLCHAIN_DIR = $tc

# --- another release's build -----------------------------------------------
# Files of a release unpacked over this folder can be older than the last
# build's output (going back to an older release, say), which Ninja would take
# as up to date. Build from scratch when the kit changed.
$builtBy = Join-Path $Root "build-release\kit-version.txt"
if (Test-Path $kitVersion) {
    $kitText = Get-Content -Raw -LiteralPath $kitVersion
    if ((Test-Path (Join-Path $Root "build-release")) -and
        (-not (Test-Path $builtBy) -or (Get-Content -Raw -LiteralPath $builtBy) -ne $kitText)) {
        Write-Host "  removing the last release's build"
        foreach ($d in "build-release", "build-recompiler", "generated") {
            $p = Join-Path $Root $d
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
        }
    }
    New-Item -ItemType Directory -Force (Join-Path $Root "build-release") | Out-Null
    Copy-Item -LiteralPath $kitVersion $builtBy -Force
}

# --- recompile and build ------------------------------------------------
Step "Recompiling and building the game from your disc" 0.15
$setup = Join-Path $PSScriptRoot "setup.ps1"
if ($Prepare) {
    # Turn setup.ps1's steps and Ninja's [n/m] counters into progress lines.
    $from = 0.15; $to = 0.35; $what = "Building the recompiler"; $last = -1
    $ErrorActionPreference = "Continue"   # the build tools log to stderr; that is not an error
    & powershell -NoProfile -ExecutionPolicy Bypass -File $setup $Cue 2>&1 | ForEach-Object {
        $line = "$_"
        [Console]::Out.WriteLine($line)
        if     ($line -match '^== Disc ==')        { $from = 0.35; $to = 0.35; $what = "Checking your disc" }
        elseif ($line -match '^== Recompile ')     { $from = 0.38; $to = 0.38; $what = "Recompiling the game's code" }
        elseif ($line -match '^== Build ')         { $from = 0.45; $to = 0.94; $what = "Building the game" }
        elseif ($line -notmatch '^\[(\d+)/(\d+)\]') { return }
        $at = $from
        if ($line -match '^\[(\d+)/(\d+)\]') { $at = $from + ($to - $from) * [double]$Matches[1] / [math]::Max(1, [double]$Matches[2]) }
        $at = [math]::Round($at, 2)
        if ($at -gt $last) {
            $last = $at
            [Console]::Out.WriteLine(("progress {0} {1}" -f $at.ToString([Globalization.CultureInfo]::InvariantCulture), $what))
        }
    }
    $ErrorActionPreference = "Stop"
} else {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $setup $Cue
}
if ($LASTEXITCODE -eq 3) {
    $why = "That disc image isn't Eggs of Steel (USA, SLUS-00751), or a file it needs is missing."
    if ($Prepare) { [Console]::Out.WriteLine("wrong-input game $why") }
    Fail $why 3
}
if ($LASTEXITCODE -ne 0) { Fail "the build stopped (see the messages above)" }

# --- tidy play folder -----------------------------------------------------
# Only what the game needs, away from build-release's clutter. Rerunning keeps
# the player's settings there.
Step "Copying the game into its folder" 0.95
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "make_play_folder.ps1") -Dest $Play
if ($LASTEXITCODE -ne 0) { Fail "could not make the EggsOfSteel play folder" }

if ($want) { [IO.File]::WriteAllText($Stamp, $want) }
if ($Prepare) {
    # RecompLauncher starts the game itself (recomplauncher.json "start").
    [Console]::Out.WriteLine("progress 1 Built")
    exit 0
}

# --- shortcuts to the game ------------------------------------------------
# The exe finds its disc (disc.cfg) and game.toml beside itself. The shortcut
# adds where memory cards live: %APPDATA%\eggs-of-steel-recomp (standard
# 128 KB .mcd images that emulators can read), the same as EggsOfSteel.ps1.
Step "Shortcuts"
$exe = Get-ChildItem -Path (Join-Path $Root "EggsOfSteel") -Filter "Eggs_of_Steel*.exe" -File | Select-Object -First 1
if (-not $exe) { Fail "Eggs_of_Steel.exe not found in the EggsOfSteel play folder" }
$cards = Join-Path $env:APPDATA "eggs-of-steel-recomp"
New-Item -ItemType Directory -Force $cards | Out-Null
function New-GameShortcut([string]$lnkPath) {
    # Shell.Application, not WScript.Shell: that one fails on letters outside the
    # PC's own code page. It fills in an existing (here empty) .lnk file.
    [IO.File]::WriteAllBytes($lnkPath, [byte[]]@())
    $dir = (New-Object -ComObject Shell.Application).NameSpace([string](Split-Path -Parent $lnkPath))
    $l = $dir.ParseName([string](Split-Path -Leaf $lnkPath)).GetLink
    $l.Path = $exe.FullName
    $l.Arguments = "--memcard-dir `"$cards`""
    $l.WorkingDirectory = $exe.DirectoryName
    $l.SetIconLocation($exe.FullName, 0)
    $l.Description = "Eggs of Steel Recompiled"
    $l.Save($lnkPath)
    Write-Host "  $lnkPath"
}
New-GameShortcut (Join-Path $Root "Eggs of Steel.lnk")
if (-not $NoPause) {
    $ans = Read-Host "  Add an Eggs of Steel shortcut to your desktop too? [Y/n]"
    if ($ans -notmatch '^\s*[nN]') {
        New-GameShortcut (Join-Path ([Environment]::GetFolderPath("Desktop")) "Eggs of Steel.lnk")
    }
}

Write-Host ""
Write-Host "Eggs of Steel is built. Start it with the 'Eggs of Steel' shortcut" -ForegroundColor Green
Write-Host "Your memory cards are in $cards." -ForegroundColor Green
if (-not $NoPause) { Read-Host "Press Enter to close" | Out-Null }
