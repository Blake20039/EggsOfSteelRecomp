# Eggs of Steel — Recompiled

<a href="https://recomplauncher.com/game/eggsofsteelrecomp"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>

A native PC build of *Eggs of Steel: Charlie's Eggcellent Adventure*
(PlayStation, USA, SLUS-00751). The game's MIPS executable is statically
recompiled to C by [psxrecomp](https://github.com/RetroPortingToolKit/psxrecomp)
and linked against a runtime that stands in for the console hardware. It is an
ordinary Windows program, not an emulator.

**This repository contains no game data.** No disc image, no extracted
executable, no BIOS, no recompiled code. You build everything from your own
copy of the game.

## Status

| Area | State |
| --- | --- |
| Boot, Atlus/Enix logos, intro movie (STR/MDEC), title menu | works |
| New game, memory-card prompt, loading, MomSteel hub, pause menu, entering a level | works in scripted tests |
| Attract-mode demos (all three) | work |
| Music / sound effects | audible in captures; not yet compared against hardware |
| Memory card saves | card images are created; an actual in-game save is not yet tested |
| 100,000-frame unattended soak (idle: title, intro, demos) | passes: no unknown dispatch, no unsupported instruction, no silent CD reads |
| Platforms | Windows 10/11 x64 only so far; Linux / Steam Deck not attempted |

Known gaps: a full playthrough has not been attempted; audio not compared
against a reference; F11 is not bound to fullscreen yet (use Alt+Enter); volume
can be set to 0 in `settings.toml`, but there is no mute key yet.

How the code runs: `SLUS_007.51` (the only executable on the disc, loaded at
`0x80012000`) is recompiled to C at build time. Levels, graphics and sound are
streamed from your disc image at run time (`TEST.DLV` and the `PSX\` folder).

## Quick start: release kit (Windows 10/11 x64)

The [Releases](https://github.com/Blake20039/EggsOfSteelRecomp/releases)
page has a build kit, `EggsOfSteel-<version>-windows-x64-kit.zip`. Like this
repository it holds no game code; it builds the game from your disc without
Git or any manual setup.

1. Unzip it to a short path, for example `C:\Games\EggsOfSteel`.
2. Run **Build Eggs of Steel.bat** and choose your `.cue` or `.chd` (see the
   disc requirements below). The first run downloads the RetroPorting toolchain
   (about 200 MB, checked by SHA-256) into the kit's `toolchain\` folder, then
   runs `scripts\setup.ps1`.
3. Start the game with the **Eggs of Steel** shortcut the build made (in the
   kit folder, and on the desktop if you said yes).

The build copies just what the game needs into the kit's `EggsOfSteel\`
folder (`scripts\make_play_folder.ps1`); your settings live there, and the
shortcut keeps memory cards in `%APPDATA%\eggs-of-steel-recomp\`. Running the
build again replaces the game files and keeps your settings. The folder holds
code compiled from your disc: it is for your own use, do not share it.

### RecompLauncher

[RecompLauncher](https://recomplauncher.com/game/eggsofsteelrecomp) installs
the kit from this repository's releases and reads `recomplauncher.json` at its
top. Its Easy Setup asks for your disc image, checks it and runs the build
without a window (`Build Eggs of Steel.bat -Prepare`). Play then goes straight
into the game. Window mode, V-Sync and volume are on the game's page, and
"Controls and More Options" there opens the game's own settings window first.

Under the launcher, memory cards are in the game's `recompdata\saves` folder
instead of `%APPDATA%`. To keep playing from existing cards, copy your `.mcd`
files there. Each new release builds again by itself.

Windows only, like the kit: untested on Linux, Proton and the Steam Deck.

### Publishing a release (maintainers)

1. Bump `VERSION` and commit.
2. Tag `v<VERSION>` and push the tag. `.github/workflows/release.yml` checks
   out the repo with its submodules, runs `scripts/package_kit.py` (which
   refuses to package anything that looks like game data) and publishes the
   kit zip as a GitHub Release. Running the workflow by hand from the Actions
   tab builds the zip as a workflow artifact without releasing.

`python scripts/package_kit.py` builds the same zip locally into `dist\`.

The rest of this section is for building from a git checkout.

## Requirements (Windows 10/11 x64)

- Your own dump of *Eggs of Steel - Charlie's Eggcellent Adventure (USA)* as
  `.cue` + `.bin` (one data track; SHA-1 of the BIN
  `242df2964eee072efe0c87254829439d5097fe4e`), or a `.chd` of the same disc.
- Git for Windows: `winget install Git.Git`
- The RetroPorting toolchain (clang, CMake, Ninja, Python, SDL3): download
  `cmake-clang-v1-windows-x64.zip` from
  [RetroPorting-Toolchains releases](https://github.com/RetroPortingToolKit/RetroPorting-Toolchains/releases)
  and unzip it to `%USERPROFILE%\retcomm-toolchain` (or set
  `PSXRECOMP_TOOLCHAIN_DIR`).
- About 15 GB free disk and 8 GB+ RAM. The generated C is ~4 million lines.

No BIOS dump is needed: the build uses the bundled open-source OpenBIOS.

## Build

```powershell
git clone --recurse-submodules <this repo> EggsOfSteelRecomp
cd EggsOfSteelRecomp
powershell -ExecutionPolicy Bypass -File scripts\install-hooks.ps1
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1 "D:\Games\Eggs of Steel (USA).cue"
```

`setup.ps1` builds the recompiler, checks your disc against the known release,
extracts the executable into `disc\` and checks its SHA-1, recompiles it into
`generated\`, builds the game into `build-release\`, and records where your
disc is so the game can stream levels, music and movies from it. All of those
folders are gitignored.

| Variable | Effect |
| --- | --- |
| `JOBS` | build parallelism. Default: one job per 4 GB of RAM. The generated C is large: too many jobs runs out of memory, and the compiler then dies without a message. |
| `EOS_SKIP_VERIFY=1` | skip the SHA-1 checks (other revisions; untested) |
| `PSXRECOMP_FRAMEWORK` | build against another psxrecomp checkout |
| `PSXRECOMP_TOOLCHAIN_DIR` | toolchain location |
| `BUILD_DIR` | build folder (default `build-release`) |

## Play

```powershell
.\EggsOfSteel.ps1
```

The launcher window opens first (settings, controls, disc check). Press Play.
Pass `--no-launcher` to go straight into the game. Set `EOS_DISC` to use a
different disc image.

At the title screen press Start, then Cross for New Game.

## Controls

Keyboard (rebind in the launcher's Controls page or `build-release\keybinds.ini`):

| PlayStation | Key |
| --- | --- |
| D-pad | Arrow keys |
| Cross / Circle / Square / Triangle | X / S / Z / A |
| L1 / R1 / L2 / R2 | Q / W / E / R |
| Start / Select | Enter / Right Shift |

Gamepads are picked up through SDL's game-controller database (Xbox,
DualShock/DualSense, Switch Pro and others) and map by position.

| Action | Key |
| --- | --- |
| Fullscreen | Alt+Enter or Ctrl+F |
| In-game menu | Esc |
| Save / load state | F5 / Shift+F5 (menu: F7) |
| Fast-forward toggle | F9 (hold: Tab) |

## Saves

Memory cards are standard 128 KB raw images (`.mcd`), readable by emulators.
`EggsOfSteel.ps1` keeps them in `%APPDATA%\eggs-of-steel-recomp\`; set
`EOS_MEMCARD_DIR` to use another folder. The game itself asks at the start of
a new game whether to autosave to the memory card.

## Options

Runtime command-line options (pass through `EggsOfSteel.ps1`):

| Option | Effect |
| --- | --- |
| `--no-launcher` | skip the launcher |
| `--disc <cue>` | disc image |
| `--memcard-dir <dir>` | memory card folder |
| `--renderer software\|opengl\|vulkan` | renderer |
| `--headless` | no window and no presenter (cannot be combined with the capture options) |
| `--capture-out <dir> --capture-every N --exit-at-frame N` | unattended run in a hidden window: write frames as PNG (`--capture-format ppm` for PPM) and exit |
| `--capture-wav <file>` | record the audio output |
| `--input-script <file>` | scripted input: lines of `<frame> BUTTON+BUTTON`, `-` releases |

`scripts\playthrough.ps1 -Out work\run1 -Frames 6000 [-InputScript <file>] [-Wav]`
wraps the capture options for debugging runs and leaves
`psx_last_run_report.json` (dispatch misses, interpreted code, CD reads) in
the output folder.

## Contributing

- Never commit game data. The pre-commit hook (`scripts\install-hooks.ps1`)
  refuses disc images, executables, saves, dumps, anything under
  `generated\`/`disc\`/`build*\`/`work\`, and any file over 2 MB.
- Never edit `generated\`. Fix the seed list (`seeds\ghidra_funcs.txt`),
  `game.toml`, or the framework, then regenerate.
- Framework fixes go to the psxrecomp submodule on branch
  `feature/eggs-of-steel-support`; commit and push them there first, then
  commit the new submodule pointer here.

## Legal

Not affiliated with or endorsed by Atlus, Sony Interactive Entertainment or
the game's developers. You must supply your own legally obtained copy of the
game. psxrecomp is licensed under PolyForm Noncommercial 1.0.0 (see
`psxrecomp\LICENSE` and `psxrecomp\PERMISSIONS.md`); this project is
noncommercial.
