# 0061: Builds for players

Date: 2026-10-08
Status: Accepted. Milestone B1 of the beta track, which the owner asked for on 8 October 2026.

## Context

The game could only be played from the editor or from a checkout of the repository. Three things stood between it and a player:
- **No build.** There were no export presets, no export templates, and no script.
- **No server address.** The game found its server only in `DESCENT_API_URL`, which no player would set. A downloaded build would have played offline.
- **No way to retire a build.** A beta changes fast. A player on an old build would meet a server that no longer takes what that build sends, and fail in ways nobody could read.

## Decision

### Two builds, from one script

[`export_presets.cfg`](../../game/export_presets.cfg) has two presets, Windows and Linux, both x86_64.
- **What is left out:** the tests, the capture and smoke tools, and GdUnit4.
- **The voice library** is exported beside each build. TwoVoIP ships Windows and Linux libraries only, so there is no macOS build yet.

[`scripts/build_client.ps1`](../../scripts/build_client.ps1) builds them:
- It exports each preset into `exports/<version>-release/<platform>/`.
- It writes the server's address beside each build, zips each folder, and writes `SHA256SUMS.txt`.
- `-DebugBuild` makes a debug build for rehearsals. Scripted players need `OS.is_debug_build()`. A debug build never goes to players.
- The first export after a change has been seen to stop part way through, so the script tries twice.

**Godot's export templates** are needed:
- the file was `Godot_v4.7.1-stable_export_templates.tpz`, 1.28 GB, from Godot's GitHub releases;
- it was checked against the official `SHA512-SUMS.txt` in `tools/godot`;
- it is installed under `%APPDATA%\Godot\export_templates\4.7.1.stable`;
- the download is kept in `tools/downloads/`, which git now ignores.

### The address beside the build

The game asks for its server's address in this order (`GameApi.configured_url`):
1. `DESCENT_API_URL` in the environment, so a developer can point any build anywhere;
2. the project setting `descent/server/api_url`.

The build script writes that setting into `override.cfg` beside the executable. Godot reads that file at start.
- **Not secret.** It is only an address. Anybody may point a game at any server, and the server decides everything anyway.
- **Changeable.** The owner can move the server without a rebuild, by editing one file.
- **https only.** The script refuses a plain-http address for anything but this machine, since the session travels in every request.

The same `override.cfg` gives a beta build its own user folder, `%APPDATA%\The Descent Beta`. A beta install never mixes with a development profile on the same machine.

A `game/override.cfg` left in the project would point the editor and the test suite at a server, so git ignores it.

### Every request names its build

- The game sends `X-Descent-Build: 0.1.0` with every request.
- The service refuses a build older than `MIN_CLIENT_BUILD`, before doing anything for it ([`client_build.ts`](../../services/game-api/src/client_build.ts)). The answer is `426 client_outdated`, with the build needed and, from `CLIENT_DOWNLOAD_URL`, where to get it.
- **In the game:** the menu says "This build is too old to play online. Get build 0.2.0." and shows where to get it. The camp says why it cannot go down. Offline play is untouched.
- **A request naming no build is not refused.** The wallet sign-in page runs in a browser, and the operator's tools are not the game. Every build ever handed out names itself, so this lets no old game build past.
- **Something that is not a build number,** such as `latest` or `0.2.0-beta`, is refused as outdated.

The build is now **0.1.0**, the first beta, in `project.godot` and `GameVersion.BUILD`. `project_config_test` already holds the two together.

## Tests

| Suite | What it covers |
|---|---|
| `client_build.test.ts` (7) | Build numbers parsed and compared part by part, so 0.10 comes after 0.9; older refused with the build and the address; that build and newer served; not-a-build refused; refused on a signed-in route too, and before anything was done for it; no build named, let through; health and readiness never guarded |
| `client_build_test.gd` (7) | No address, offline; the address the build was made with found; every request names the build; the build matches the project's; an outdated refusal remembered and said once; only an https download address shown; the camp says why |

**The real build:**
- **Exported** for Windows and Linux.
- **Signed in:** run headless against a local server, it read `override.cfg` and signed in.
- **Refused:** against a server serving 0.2.0 and up, it was refused (426) and said so.
- **Own folder:** with the user-folder setting, it kept everything in `%APPDATA%\The Descent Beta`.

**Deliberate breaks:** two were made, and each was caught:
- the server serving any build that parses;
- the game no longer naming its build.

## Consequences

- **Unsigned.** Windows will warn about an unknown publisher until the owner buys a code-signing certificate. The presets have signing off.
- **No macOS build** until the voice library has a macOS binary, or the game ships without voice there.
- **Bumping the build is a release.** Change `config/version` and `GameVersion.BUILD` together, build, and raise `MIN_CLIENT_BUILD` once players have the new zip.
