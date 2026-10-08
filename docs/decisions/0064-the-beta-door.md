# 0064: The beta's door

Date: 2026-10-08
Status: Accepted, with three choices flagged for the owner below. Milestone B3 of the beta track.

## Context

A closed beta lets in the people it invited, and only once they have agreed to its terms. It also needs a way to deal with a player who spoils it for others.

None of that existed:
- any device could make an account and play;
- there were no terms to accept and no age to confirm;
- reports of what players said were stored, and nothing could read them (decision 0057);
- a suspension had no end and no way to be set.

## Decision

### The door: the terms, then an invite

On a public server, every signed-in route answers `403 terms_needed` until the account has accepted the terms served, and then `403 not_invited` until it has redeemed an invite code. The check runs in `requireSession`, beside the suspension check, so no route can forget it.

**What stays open:**
- signing in and refreshing;
- the door's own routes, marked `betaOpen`:
  - `GET /v1/beta/status`: what this account still needs;
  - `POST /v1/beta/terms`: the version accepted, and `adult: true`;
  - `POST /v1/beta/redeem`: an invite code.

**The terms:**
- Accepted by version. A version other than the one served is refused (`409 terms_changed`).
- Changing either page means changing `TERMS_VERSION`, and everybody accepts again before playing.
- `adult: false` is refused (`too_young`).
- The minimum age is `BETA_MIN_AGE`, 18 by default.

**Invite codes:**
- Sixteen characters from Crockford's alphabet, in fours: `7KQ2-M9PX-4TRB-HW8C`, eighty bits.
- Kept only as SHA-256. Read however they are typed: in lower case, with spaces, or without dashes.
- Good for a set number of uses until they expire. A code's last use is taken under a row lock, so two accounts cannot both have it.
- One answer for a code that is unknown, used up or expired: `invalid_code`, ten tries an hour.
- Who redeemed what is kept, so a code passed around can be found and withdrawn.

**Where it applies:**
- On a beta server the door is invite only unless `BETA_INVITE_ONLY=0`.
- Terms apply on any public server.
- Locally and in tests the door is open, so every existing suite and tool works unchanged.

### In the game

The main menu's first-run panel ([`FirstRunPanel`](../../game/src/scenes/ui/first_run_panel.gd)) asks, once signed in, for what the server says is still needed. Then it asks the telemetry question (decision 0063).

- **The terms:** "I'M 18+, ACCEPT", "READ THEM", which opens both pages in the browser (only the server's own pages), or "NOT NOW".
- **The code:** a text box, so a code sent in a message can be pasted.
- **"Not now" answers nothing.** The player can still play offline, and PLAY asks again.
- **In words:** a refusal is said plainly ("That code was not accepted"), and the camp says why it cannot go down.

### The pages

The service serves `/terms` and `/privacy` ([`public/beta`](../../services/game-api/public/beta)):
- with the version and the age written in;
- under the same strict content policy as the sign-in page.

Both are **drafts written by the team, marked as drafts**, until a lawyer reads them:
- The **terms** cover who may play, an unfinished beta that may be wiped, no real money, conduct, reports and suspension, and ending the beta.
- The **privacy notice** lists everything kept, why and for how long: the account; what is owned; the marks against trading between one player's accounts (180 days); chat, kept only with a report (30 days); voice (never recorded); telemetry (opt-in, 90 days); and server logs.
- Two blanks are left for the owner: a contact address, and the hosting company.

### The operator's command

`npm run admin` in a checkout, or `docker compose exec api node dist/admin.js` on the server ([`admin.ts`](../../services/game-api/src/admin.ts)). It reads only `DATABASE_URL`, and nothing of it is reachable over HTTP.

| Command | What it does |
|---|---|
| `invites:create --count 10 --uses 1 --days 30 --note "who for"` | Prints new codes, once; only their hashes are kept |
| `invites:list`, `invites:withdraw <id>` | What codes exist, how many were redeemed; spends a code's remaining uses |
| `reports:list [--days 7] [--all]`, `reports:review <id>` | Unreviewed chat reports, with who reported whom and the lines; marks one reviewed |
| `account:find`, `account:suspend <name> --reason ... [--days 7]`, `account:restore` | By username or id. A suspension needs a reason, and may end |
| `crashes:list [--days 7]` | The crash reports players chose to send (decision 0063) |

**Suspensions now end:**
- An account suspended with `--days` is let back in once the time has passed: at once by the session check and by refresh, and tidied by the hourly sweep.
- A suspended account's requests answer `account_suspended`, with the end, and the game says so in the menu.

## For the owner

1. **No wallet in the closed beta.** With no token deployed for anybody to hold, a beta server admits the accounts it invited without a wallet, which testnet never does (decision 0014). The entry holding returns when the token is deployed (10b) and the beta becomes a testnet server. This is a deliberate exception, not a weakening: the invite takes the holding's place as the way in.
2. **The age.** 18 is a placeholder: the token theme and voice chat with strangers argue for adults. Counsel should set it.
3. **The pages.** Both are drafts. A lawyer reads them before any public test, and the contact address and the hosting company are filled in before the closed one.

## Tests

| Suite | What it covers |
|---|---|
| `beta.test.ts` (8) | **The door:** the terms, then an invite, then in; only the terms served, from someone old enough; a code spent once per use and never past its end; a code read however it is typed, kept only as a hash; never in the way of signing in. **A suspension:** everything refused until its end, with the end said, refresh refused and then allowed, and the sweep tidies it. **The pages:** served with version, age and the draft notice, under the strict policy. **The operator:** codes minted that let accounts in, a suspension by name, and no suspension without a reason |
| `beta_door_test.gd` (8) | The server's answer read as the door; terms first, then the code, then telemetry; the server's age; "not now" answers nothing; the code box only when a code is asked; offline, no door; refusals in words; the camp says why |

**Deliberate breaks:** two were made, and each was caught:
- the invite check skipped;
- a code spent past its uses.

## Consequences

- **A player with no invite can still play offline.** Nothing offline touches the server's economy.
- **A suspended player in an instance** finishes what they were doing there. Everything they then ask of the service is refused, settlement aside: the instance server settles a run under its own credential.
- **Moderation is one person at a terminal.** There is no web view, and no rule for what a report leads to. That policy is still the owner's (decision 0057).
