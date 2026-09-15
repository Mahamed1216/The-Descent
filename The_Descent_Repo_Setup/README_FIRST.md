# The Descent — Repository Setup Pack

Paste this entire folder into the root of **The Descent** project, beside
`CLAUDE.md` and `START_HERE.md`.

This pack contains a verified manifest and Windows scripts for obtaining the
third-party repositories used by the project. The repositories themselves are
not embedded in the ZIP because they are large, update independently, and
several are development tools rather than game code.

## Recommended first setup (Windows)

1. Install Git for Windows and Godot 4.x.
2. Open PowerShell in this folder.
3. Allow scripts for this PowerShell window only:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass
   ```

4. Download every repository into the ignored `repositories` folder:

   ```powershell
   .\setup_windows.ps1 -DownloadAll
   ```

5. Install only the dependencies recommended for the first playable build:

   ```powershell
   .\setup_windows.ps1 -InstallCore
   ```

6. Tell Claude Opus to read `CLAUDE_REPO_RULES.md` before it changes the game.

The scripts never delete a repository or overwrite an installed Godot add-on.
If a destination already exists, they stop and tell you what needs attention.

## What to install at each stage

| Stage | Use now | Purpose |
|---|---|---|
| Prototype | GdUnit4, GDScript Toolkit | Tests, formatting and linting |
| Prototype reference | Godot demos, Game Programming Patterns | Examples and architecture guidance |
| Vertical slice | Pixelorama | Pixel-art production |
| When AI becomes complex | Beehave | Behaviour trees |
| Optional level workflow | LDtk | External 2D level editor |
| Multiplayer milestone | Netfox, Nakama, Sentry | Networking, services, crash reporting |
| Blockchain milestone | Foundry, OpenZeppelin, viem | Contracts and wallet/backend integration |

Do not run multiplayer or blockchain code in the first gameplay prototype.
Prove combat, darkness, looting, extraction and one complete dungeon floor
offline first.

## Commands

```powershell
# Download every source repository for inspection/offline access
.\setup_windows.ps1 -DownloadAll

# Copy GdUnit4 into game/addons and create a linting Python environment
.\setup_windows.ps1 -InstallCore

# Copy Beehave into game/addons
.\setup_windows.ps1 -InstallAI

# Copy Netfox and Nakama add-ons (later milestone only)
.\setup_windows.ps1 -InstallMultiplayer

# Create a contracts folder with Foundry and install OpenZeppelin
.\setup_windows.ps1 -InstallBlockchain

# Show paths and status without changing anything
.\setup_windows.ps1 -Status
```

`repositories/` is intentionally ignored by Git. Code that must ship with the
game is copied into `game/addons/` without its original nested `.git` folder.
Preserve all upstream license files and record the exact commit used before a
public release.

