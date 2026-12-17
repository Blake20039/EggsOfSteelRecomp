**Windows 10/11 x64 build kit.** It contains no game code or data: it builds Eggs of Steel from your own disc image.

1. Download `EggsOfSteel-@VERSION@-windows-x64-kit.zip` and unzip it to a short path (for example `C:\Games\EggsOfSteel`).
2. Double-click **Build Eggs of Steel.bat** and choose your Eggs of Steel (USA, SLUS-00751) `.cue` or `.chd`. The first build downloads the build tools (about 200 MB) and takes a few minutes.
3. Start the game with the **Eggs of Steel** shortcut (kit folder, or desktop if you said yes). It opens `EggsOfSteel\Eggs_of_Steel.exe`: a tidy folder with just the game and your settings. Memory cards go to `%APPDATA%\eggs-of-steel-recomp`.

Git and other installs are not needed. Updating: see `START_HERE.txt` to keep your settings.

[RecompLauncher](https://recomplauncher.com/game/eggsofsteelrecomp) can do all of this for you: its Easy Setup asks for your disc image, builds the game and starts it.

**New in 0.1.2**

- The build works in folders with accented or non-English letters (for example `C:\Users\José`).

**New in 0.1.1**

- RecompLauncher support: Easy Setup, video and volume settings on the game's page, and memory cards kept with the game.
- `.chd` disc images are accepted.
- Fixed: the build needed Git on the PC. It no longer does.
