# 0063: Telemetry and crash reports

Date: 2026-10-08
Status: Accepted. Milestone 12c of the [Phase 12 plan](../PHASE_12_PLAN.md), built as part of the beta track. It follows the owner's choice of 8 October 2026: opt-in, to our own service, kept ninety days.

## Context

A beta tells its makers what breaks, but only if what breaks reaches them. The game had no crash reports and no statistics.

The owner chose the narrowest way to have them:
- nothing without the player's yes;
- no third party;
- ninety days, then gone;
- deletable on request.

Telemetry is personal data in most places. So the design starts from what is not sent.

## Decision

### Nothing before a yes

`GameSettings.telemetry_consent` holds the answer: unasked, yes or no.
- **Asked once.** A beta build asks its player in a panel over the main menu ([`FirstRunPanel`](../../game/src/scenes/ui/first_run_panel.gd)) before they go down.
- **Escape answers nothing**, and they are asked again next time.
- **Changeable.** The settings' new **PRIVACY** page turns it on or off, and can have what was sent forgotten.
- **Unasked counts as no.** Until the player says yes, nothing is even held: [`TelemetryQueue`](../../game/src/domain/telemetry/telemetry_queue.gd) checks the answer as each event arrives.
- **A no lets go of everything** waiting, a crash report included.
- **Only a build with a server asks.** The editor offline, a test and a tool never do.

### What is sent, and what is not

Events go to the service under a **random id made for telemetry alone**. It is not the account, not the install id the marks are made from (decision 0044), and it travels with no session.

| Kind | Fields, each listed and limited by the service |
|---|---|
| session | system (windows, linux, macos, other), graphics kind, quality, 2D or 3D, window size |
| run | extracted, died or abandoned; depth; biome; seconds on the floor; online |
| performance | menu, camp, floor or online; mean and lowest frames a second; memory |
| error | what the engine said, where, and how many times; each error once a session, twenty at most |

The service keeps **only these fields** ([`telemetry.ts`](../../services/game-api/src/telemetry/telemetry.ts)):
- A field nobody listed refuses the **whole batch**. A client cannot slip anything in by adding it.
- Words are printable ASCII only.
- A time more than a week from the server's is refused.
- A batch whose build disagrees with the build header is refused.

The tables have no column for an account, an address or an install mark.

### Crashes

Two ways in:
- **Errors** the engine logs reach a [`TelemetryLogger`](../../game/src/domain/telemetry/telemetry_logger.gd), registered with `OS.add_logger`. It is thread-safe, takes errors and script errors only, and holds a hundred at most between readings.
- **A session that never closed.** The game leaves a mark while it runs and removes it on a clean exit. A mark found on starting means the last session crashed, or was killed. A report is made from the end of that session's log, the newest of the logs Godot set aside, and kept on disk until the player's answer says what becomes of it.

**Before anything leaves the machine**, [`TelemetryScrub`](../../game/src/domain/telemetry/telemetry_scrub.gd) takes out:
- folders under a person's name (`C:\Users\<name>`, `/home/<name>`, `/Users/<name>`), up to the next separator, so a name with a space goes whole;
- emails, wallet addresses, long hex strings, key-shaped tokens and IP addresses.

What the game was doing stays.

### Kept ninety days, forgotten on request

- **Routes:** `POST /v1/telemetry`, `POST /v1/telemetry/crash`, `DELETE /v1/telemetry/:install`. None reads a session.
- **Rate limits:** 30 batches every 10 minutes, 10 crashes an hour, 10 deletions an hour, each per address.
- **Ninety days:** the hourly sweep forgets anything older than `TELEMETRY_KEEP_DAYS` (90).
- **On request:** "Forget what was sent" on the PRIVACY page deletes everything under the id. The game then starts a new one. Holding the id, a random 128 bits only that game knows, is the right to ask.

## Tests

| Suite | What it covers |
|---|---|
| `telemetry.test.ts` (9) | Kept as listed, with no column to say whose game sent it; no session needed or taken; a batch refused whole for one unlisted field; values out of their limits refused, line breaks and old or unreadable times included; bad ids, unknown kinds and oversize batches refused; a build mismatch refused; crashes kept within their limits; one game's data forgotten on request and nobody else's; ninety days, by itself |
| `telemetry_rules_test.gd` (12) | Name folders gone, a surname with a space too; addresses, tokens, emails, IP addresses and hex gone; what the game was doing kept; logs cut at a line; printable text only; nothing kept without a yes; one event per error with a count; twenty errors at most, none again once sent; batches oldest first, held until they arrive; a bounded queue; times the service can read; a no lets go of everything |
| `telemetry_test.gd` (9) | Nothing sent before an answer; a yes sends the session and runs; nothing sent names the install or the account; a no stops everything; a crash made from a log, scrubbed, and sent only after a yes; a waiting crash thrown away at a no; the answer kept, and a file cannot invent one; the menu asks once, and Escape asks again later; PRIVACY changes the answer |

**Deliberate breaks:** three were made, and each was caught:
- the queue keeping events without a yes;
- the folder-name rule removed;
- the service keeping unlisted fields.

## Consequences

- **Errors are sent only once a session**, with a count while they wait. A repeat after its event was sent is not counted, so counts are a floor.
- **A killed game reads as a crash.** Ending it from the task manager looks the same as a crash: "did not close cleanly".
- **Nobody reads it yet.** B3's admin command lists the latest crashes. Dashboards can come later from the same tables.
- **Legal:** this needs the same review as chat and voice before any public test. The beta's privacy page says what is collected (decision 0064).
