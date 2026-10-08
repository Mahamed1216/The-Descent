# 0065: The dress rehearsal

Date: 2026-10-08
Status: Accepted. Milestone B4, the last of the beta track. The rehearsal passed.

## Context

Every part of the beta passed its own tests: the builds (0061), the host (0062), telemetry (0063) and the door (0064). None of that shows they work together:
- as players will get them;
- against the server as it will run;
- over HTTPS and UDP;
- through a crash and a restart.

The owner cannot yet rent the server. So the whole beta was rehearsed on the development machine instead: the real stack in Docker, the real exported game, real certificates and real ports.

## Decision

[`deploy/rehearse.mjs`](../../deploy/rehearse.mjs) walks the beta end to end against the stack started with `deploy/rehearsal.env` (`DESCENT_DOMAIN=localhost`, throwaway secrets, git-ignored). It drives the Windows release build as players get it, and the debug build where a scripted player is needed. Each game is given its own folder, and is made to trust Caddy's local certificate authority through `network/tls/certificate_bundle_override`.

| Part | What is checked |
|---|---|
| Signing in | The game finds its server in `override.cfg`, trusts the certificate, signs in over HTTPS, and its kept session refreshes |
| The door | A new account is asked for the terms and an invite, and nothing else is served first. The operator mints codes on the server. Accepting and redeeming let the account in |
| Telemetry | A game whose player said yes sends its session, and nothing sent names the account |
| A crash | A game killed mid-session leaves its mark. Its next start reports the crash with the end of its log, and names no folder of the player's. The operator reads it on the server |
| A run | The host starts an instance and hands out a seat. The exported game joins over UDP as its ticket says, and leaving settles the run on the server |
| A suspension | It refuses everything and says until when; restored, the account plays again |
| Forgetting | Telemetry is forgotten on request |
| An old build | A server serving 0.2.0 refuses build 0.1.0, and the game knows why |
| Backups and a restart | A backup is taken on demand, and the newest is a whole, restorable dump. A restart of the whole stack loses nothing |

**Result: 25 of 25 checks passed** on 8 October 2026.

[`docs/BETA_LAUNCH.md`](../BETA_LAUNCH.md) is the owner's runbook: what only they can do, the steps from a rented server to invited players, running it, restoring, and releasing.

## What the rehearsal found

Each was found by running the real thing, and each is fixed:

| Found | Fixed |
|---|---|
| Godot's release builds refuse a scene named on the command line, so an exported build could not be told to be an instance server | The host image makes the instance server its main scene in `override.cfg` (0062) |
| Release builds held printed lines back when piped, so the launcher never read `INSTANCE READY` | `run/flush_stdout_on_print` |
| Every instance server signed in as a player and spent the sign-up rate limit | A process with an instance credential never signs in (0062) |
| A game binary that could not be started would have stopped the whole service | The launcher hears the error, logs why, and gives the port back (0062) |
| A killed game's log was empty, since it was never flushed, so crash reports carried nothing | Every build flushes each line it prints; crash reports now carry the log up to the crash |
| The first backup ran before the API had migrated the database, so it held no tables, and the next was a day away | The backup waits for the API; `backup.sh --once` takes one on demand |
| Docker kept every container's log for ever, which the privacy notice says it does not | Every container's log rotates at 50 MB |
| The service's own image carried neither its `content/` nor the item schemas, unnoticed because CI builds it and never runs it | The host image carries both, and is the one to deploy |
| "I AM 18+ AND ACCEPT" ran out of its box | "I'M 18+, ACCEPT" |

## Consequences

- **Run it before every release.** It takes about five minutes, and must end with "The rehearsal passed."
- **What it cannot show:** people. Players have still never played together over the internet, on their own machines and networks. The first session with real players will find what a rehearsal on one machine cannot. Expect a round of fixes.
- **Windows only.** It drives the Windows build; the Linux client build is exported and zipped, but not played.
