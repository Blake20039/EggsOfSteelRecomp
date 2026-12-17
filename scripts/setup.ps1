# One-command setup: build the recompiler, extract and verify the game's
# executable from YOUR disc image, recompile it, and build the game.
#
#   powershell -ExecutionPolicy Bypass -File scripts\setup.ps1 "C:\path\Eggs of Steel (USA).cue"   (or .chd)
#
# Environment:
#   PSXRECOMP_TOOLCHAIN_DIR  RetroPorting cmake-clang toolchain (default %USERPROFILE%\retcomm-toolchain)
#   PSXRECOMP_FRAMEWORK      use another psxrecomp tree instead of the psxrecomp/ submodule
#   JOBS                     build parallelism (default: one job per 4 GB of RAM, capped at cores)
#   EOS_SKIP_VERIFY=1        skip SHA-1 checks (other disc revisions; untested)
#   BUILD_DIR                build directory (default build-release; gitignored)
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Cue)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
# CMake writes long build commands to UTF-8 .bat files, and cmd reads those in the
# console's code page: without this the build fails in folders with accented letters.
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }

# Known release: Eggs of Steel - Charlie's Eggcellent Adventure (USA),
# SLUS-00751. One data track; SLUS_007.51 is the only executable on the disc.
$KnownTrackSha1 = "242df2964eee072efe0c87254829439d5097fe4e"
$KnownExeSha1 = @{
    "SLUS_007.51" = "5697c73ba7a1b4165804fc196637ff3c44d4ede8"
}

function Step([string]$m) { Write-Host "== $m ==" -ForegroundColor Cyan }
# Exit codes: 1 failed, 3 the disc image is not the one this needs (or is incomplete).
function Fail([string]$m, [int]$code = 1) { Write-Host "setup: $m" -ForegroundColor Red; exit $code }
function Run([string]$exe, [string[]]$argv) {
    & $exe @argv
    if ($LASTEXITCODE -ne 0) { Fail "$exe $($argv -join ' ') exited $LASTEXITCODE" }
}

# --- toolchain ------------------------------------------------------------
$tc = if ($env:PSXRECOMP_TOOLCHAIN_DIR) { $env:PSXRECOMP_TOOLCHAIN_DIR } else { "$env:USERPROFILE\retcomm-toolchain" }
if (-not (Test-Path "$tc\bin\cmake.exe")) {
    Fail "toolchain not found at $tc. Download cmake-clang-v1-windows-x64.zip from https://github.com/RetroPortingToolKit/RetroPorting-Toolchains/releases and unzip it there (or set PSXRECOMP_TOOLCHAIN_DIR)."
}
$env:PSXRECOMP_TOOLCHAIN_DIR = $tc; $env:RETCOMM_TOOLCHAIN_DIR = $tc
$gitBin = @("C:\Program Files\Git\cmd", "C:\Program Files\Git\bin") -join ";"
# Toolchain bin first: a foreign libstdc++ earlier on PATH breaks the tools
# (psxrecomp/docs/WINDOWS_TOOLCHAIN_TRAPS.md).
$env:Path = "$tc\bin;$tc\python;$gitBin;$env:Path"
$env:CC = "$tc\bin\clang.exe"; $env:CXX = "$tc\bin\clang++.exe"
$env:AR = "$tc\bin\llvm-ar.exe"; $env:RANLIB = "$tc\bin\llvm-ranlib.exe"
$env:RETCOMM_PYTHON = "$tc\python\python.exe"
$env:PYTHONHOME = $null; $env:PYTHONPATH = $null; $env:PYTHONNOUSERSITE = "1"
$env:PYTHONUNBUFFERED = "1"   # build output as it happens, for the progress lines
$env:ZLIB_ROOT = "$tc\deps"; $env:SDL3_DIR = "$tc\deps\lib\cmake\SDL3"
$Python = "$tc\python\python.exe"

$jobs = $env:JOBS
if (-not $jobs) {
    $gb = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $jobs = [math]::Max(1, [math]::Min([math]::Floor($gb / 4), [Environment]::ProcessorCount))
}
$env:CMAKE_BUILD_PARALLEL_LEVEL = "$jobs"
$BuildDir = if ($env:BUILD_DIR) { $env:BUILD_DIR } else { "build-release" }

# --- framework ------------------------------------------------------------
Step "Framework"
if ($env:PSXRECOMP_FRAMEWORK) {
    $Fw = (Resolve-Path $env:PSXRECOMP_FRAMEWORK).Path
    Write-Host "  using PSXRECOMP_FRAMEWORK=$Fw"
} else {
    $Fw = Join-Path $Root "psxrecomp"
    if (-not (Test-Path "$Fw\runtime\runtime.cmake") -or -not (Test-Path "$Root\recomp-ui\src")) {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail "git not found (install Git for Windows) and psxrecomp/ or recomp-ui/ is missing" }
        Write-Host "  fetching submodules"
        Run git @("-C", $Root, "submodule", "update", "--init", "--recursive")
    }
}
# The recompiler itself, as the framework's tools/ci/build_emitters.sh builds
# it, but without bash: players may not have Git, the toolchain's busybox bash
# cannot run that script, and Git's bash hands CMake /e/... paths when a folder
# name starts with "~".
$tcFwd = $tc.Replace("\", "/")
Run "$tc\bin\cmake.exe" @("-S", "$Fw\recompiler".Replace("\", "/"), "-B", "build-recompiler", "-G", "Ninja",
    "-DCMAKE_BUILD_TYPE=Release", "-DPSXRECOMP_STATIC_CLI=ON",
    "-DCMAKE_C_COMPILER=$tcFwd/bin/clang.exe", "-DCMAKE_CXX_COMPILER=$tcFwd/bin/clang++.exe")
Run "$tc\bin\cmake.exe" @("--build", "build-recompiler", "--target", "psxrecomp-game", "psxrecomp-bios", "-j$jobs")

# --- disc -----------------------------------------------------------------
Step "Disc"
if (-not (Test-Path -LiteralPath $Cue)) { Fail "disc image not found: $Cue" 3 }
$CueAbs = (Resolve-Path -LiteralPath $Cue).Path
$IsChd = $CueAbs -match '\.chd$'
if ($IsChd) {
    # The recompile step below reads the CHD itself: it checks the uncompressed
    # track against game.toml's known SHA-1 and extracts the executable.
    Write-Host "  CHD: checked in the recompile step"
} else {
    $trackLine = Select-String -LiteralPath $CueAbs -Pattern 'FILE\s+"(.+)"' | Select-Object -First 1
    if (-not $trackLine) { Fail "no FILE line in $CueAbs" 3 }
    $Bin = Join-Path (Split-Path -Parent $CueAbs) $trackLine.Matches[0].Groups[1].Value
    if (-not (Test-Path -LiteralPath $Bin)) { Fail "data track missing: $Bin" 3 }

    $skip = $env:EOS_SKIP_VERIFY -eq "1"
    if (-not $skip) {
        Write-Host "  hashing data track (SHA-1)..."
        $h = (Get-FileHash -LiteralPath $Bin -Algorithm SHA1).Hash.ToLower()
        if ($h -ne $KnownTrackSha1) { Fail "data track SHA-1 $h is not the known USA release ($KnownTrackSha1). Set EOS_SKIP_VERIFY=1 to try anyway." 3 }
        Write-Host "  data track OK"
    }

    Step "Extract executables"
    $DiscDir = Join-Path $Root "disc"
    $lines = & $Python -I (Join-Path $PSScriptRoot "extract_disc.py") $CueAbs --out $DiscDir
    if ($LASTEXITCODE -ne 0) { Fail "extract_disc.py failed" }
    foreach ($l in $lines) {
        Write-Host "  $l"
        $parts = $l -split ' '
        if ($parts[0] -eq "boot") { continue }
        $want = $KnownExeSha1[$parts[0]]
        if ($skip) { continue }
        if (-not $want) { Fail "unexpected executable $($parts[0]) on disc; set EOS_SKIP_VERIFY=1 to continue" 3 }
        if ($parts[1] -ne $want) { Fail "$($parts[0]) SHA-1 $($parts[1]) != $want" 3 }
    }
}

# game.toml carries a portable placeholder for the disc; the real path is
# passed on the command line and recorded in disc.cfg.

# --- recompile ------------------------------------------------------------
Step "Recompile (generate)"
& $Python "$Fw\psxrecomp_cli.py" generate --config game.toml --project-root . --disc $CueAbs
if ($LASTEXITCODE -eq 3) { Fail "the disc image is not the known USA release" 3 }   # EXIT_VERIFY
if ($LASTEXITCODE -ne 0) { Fail "generate exited $LASTEXITCODE" }
if ($IsChd) {
    # Reading a CHD leaves an uncompressed copy of it in disc\; the game plays from the CHD.
    Get-ChildItem -LiteralPath (Join-Path $Root "disc") -File | Where-Object { $_.Extension -in ".bin", ".cue" } | Remove-Item -Force
}

# --- build ----------------------------------------------------------------
Step "Build ($jobs jobs) -> $BuildDir"
$rebuild = @("$Fw\psxrecomp_cli.py", "rebuild", "--config", "game.toml", "--project-root", ".", "--build-dir", $BuildDir, "--no-pgo")
if ($env:PSXRECOMP_FRAMEWORK) { $rebuild += @("--cmake-extra", "-DPSXRECOMP_ROOT=$Fw") }
Run $Python $rebuild

# --- remember the disc so the game streams levels / audio / movies from it --
$exe = Get-ChildItem -Path $BuildDir -Filter "Eggs*.exe" -File | Select-Object -First 1
if (-not $exe) { Fail "built executable not found in $BuildDir" }
[IO.File]::WriteAllText((Join-Path $exe.DirectoryName "disc.cfg"), $CueAbs + "`n")
[IO.File]::WriteAllText((Join-Path $Root "disc.cfg"), $CueAbs + "`n")

$left = Get-Process -Name cc1, cc1plus, clang, "clang++", ninja, cmake -ErrorAction SilentlyContinue
if ($left) { Write-Warning "compiler processes still running: $(($left | ForEach-Object { "$($_.Name)#$($_.Id)" }) -join ', ')" }

Step "Done"
Write-Host "  game: $($exe.FullName)"
Write-Host "  play: .\EggsOfSteel.ps1"
