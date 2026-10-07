# 0052: Usernames

Date: 2026-10-07
Status: Accepted. Milestone 11a of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested**, with a live run of the game against a local server.
- **Shown so far** on the wallet and vault panels. Nameplates, the party's health bars, invites and chat follow in 11b to 11f.

## Context

The owner asked on 7 October 2026: "Players, after signing in with their wallets should be able to pick a user name."

Phase 11 puts strangers in one dungeon. Nameplates, party bars, invites, skulls and chat all need a name. Neither an account's id nor a wallet's address will do: one means nothing to a player, and the other ties play to holdings anyone can look up.

A name other players see brings its own threats:
- passing for the game's staff or its partners;
- passing for a wallet, or for another player;
- offensive names;
- taking a name the moment its owner gives it up;
- two players asking for one name at the same moment.

## Decision

### The rules

| Rule | What it means |
|---|---|
| **Shape** | 3 to 16 letters, digits or underscores, starting with a letter. ASCII only, so no letter from another alphabet can pass for a Latin one. |
| **Unique, ignoring case** | `Wanderer` and `wanderer` are one name. The database's unique index decides between two players asking at once. |
| **Reserved** | A reserved word may not begin or end a name, or be one of its underscore-separated words: administrator, admin, moderator, official, robinhood, thedescent, descent, support, staff, system, server, developer. The short ones (mod, gm, dev, null, undefined) count only as a whole word. So `AdminBob`, `BobAdmin`, `the_mod`, `RobinHoodFan` and `Gm_Bob` are refused, and `Badminton`, `Modesty`, `Devon` and `Gemma` are not. |
| **Offensive** | The words in `services/game-api/content/names.json`. Long words count anywhere in the name, underscores removed; short ones only as a whole word. Digits read as the letters they imitate: 0 o, 1 i, 3 e, 4 a, 5 s, 7 t, 8 b, 9 g. So `Sh1tLord` and `W4nk` are refused, and `Cassandra`, `Essex`, `Therapist`, `Swanky` and `Peacock` are not. |
| **Not an address** | `Ox` followed by four or more hex digits is refused, a letter O standing in for the zero. `Oxford` and `Fox1999` are fine. |
| **Held** | A name given up stays held for 30 days. Only its last owner may take it back in that time. |
| **Changes** | The first name is free, and so is one change of it. After that, a name may change once every 30 days. |

The change limits are the owner's placeholders. A token fee for a change would be a sink, and that is the owner's call. The word lists are content, so the owner can extend them without code.

### The service

- **Migration 0019:**
  - `accounts.username`, checked against the shape;
  - a unique index on `lower(username)`;
  - `username_changed_at`;
  - `username_history`, which records who held which name, when they chose it and when they gave it up. The hold and the change limit are worked out from it.
- **`POST /v1/account/username`** takes `{username}` from a signed-in session, 20 times an hour. The schema refuses any other field, so no request can name another account.
  - It answers `{username}`, the name now held. Asking again for the same name changes nothing.
  - A name that can never be anybody's gets a 400: `bad_shape`, `reserved`, `offensive` or `looks_like_address`.
  - A name that is somebody's, or a change asked too soon, gets a 409: `taken`, `recently_used` or `too_soon`, the last two with `until`.
- **`GET /v1/account`** now includes `username`, null when the account has none.
- **The name belongs to the account**, not the wallet. Linking a wallet keeps it. Signing in with another wallet plays as that wallet's account, with that account's name.

### The game

- **`UsernameChoice`** (`src/domain/account/username_choice.gd`) is one choice of name:
  - it takes only what a name may hold, as the player types;
  - it never sends a name that is too short or is already the account's;
  - it turns every answer into words.

  The server decides everything else. As with the wallet's and the vault's code, what each answer means lives in `take_saved`, which tests drive with answers of their own.
- **The wallet panel asks once a wallet signs in.** After a sign-in or a link, the panel reads the account again. If the server says the account has no name, the panel asks for one at once, with SAVE THIS NAME and LATER. An account the server could not answer for is never asked.
- **Any signed-in account can choose or change its name** from the same panel: CHOOSE MY NAME, or CHANGE MY NAME once it has one. A device account without a wallet is offered it too, so the panel can show four buttons. A fourth moves them all up a row, clear of the hint at the bottom.
- **While a name is typed, the keyboard types.** Every printable key goes to the name, so W, S, E and the space bar never move between buttons or press one. Escape leaves the name, not the panel. The panel will not close while a name is being saved.
- **Where it shows:**
  - the wallet and vault panels' headers, in place of the account's id;
  - the wallet panel's words ("Other players see you as …").

### What this leaves for later milestones

- **Device accounts are offered a name, not asked for one.** The plan says device accounts are asked too. The moment that matters is before playing with strangers, so 11c asks before queueing any account without a name. The plan's 11c row now says so.
- **A person cannot yet rename an account.** A name that slips past the lists stays until its owner changes it. Reports come with chat in 11f, and a moderator's rename belongs there.

## Tests

| Suite | What it covers |
|---|---|
| `usernames.test.ts` (10) | Shape; address-like names; reserved words, with innocent words that hold them; offensive words, with digits for letters; choosing a name and reading it back; refusals by name, and a request with an extra field refused; unique ignoring case, including two players asking at once; the same name again changing nothing; the first change free, then one every 30 days, with `until`; a given-up name held 30 days, then anybody's |
| `username_choice_test.gd` (10) | What typing takes; sixteen at most; nothing typed unless a name is being chosen; too short or the same name never sent; a saved name becoming the account's; every refusal in words, with the name kept to try again; when the next change opens; no answer and an unknown answer; backing out, but not while saving; every change redrawn |
| `wallet_panel_test.gd` (+8, 16 in all) | Offered when signed in, with which name the account has; offered without a wallet, with four buttons fitting the plate; asked after a sign-in only when the account has none; never asked when the server has not answered; typing through the menu's keys without pressing or moving between buttons; a refusal under the name and a saved name becoming the account's; no closing while saving; a name asked after a link drawn plain, not green |
| `vault_book_test.gd` | The account's name read, and none when it has none |

**Deliberate breaks.** Four to the service and four to the game were each caught. One game test at first let a break through: a space that pressed SAVE. In tests the request fails at once, so the stray save left no trace. The test now records every stage the name passes through.

**The captures** are `12a_wallet_name_typing` to `12d_wallet_named`, from `tools/capture_menu.tscn`, and were reviewed. The review found a name asked straight after a link drawn green, as good news; it is now plain, with a test.

**Live, on this machine,** `tools/wallet_smoke.tscn` ran against the local server:
1. It linked a wallet to its device account.
2. It signed a fresh wallet in as that wallet's own account.
3. It named the account `Smokefqdmjs` through `UsernameChoice`, and read the name back from the server.
4. The server refused `AdminSmoke`, and the game said so in words.

## Consequences

- **No word list is complete.** People invent spellings, and the lists are English. Reports and a moderator's rename (11f) are the backstop. Until then, a name that slips past the lists stays.
- **ASCII only.** A player whose name is written in another alphabet cannot use it. That is the price of refusing lookalike letters. A confusables check could replace the rule later.
- **Near-duplicates are allowed.** `Wanderer` and `Wanderer_` are different names. Skulls and parties will belong to accounts, not names, so a lookalike gains no reputation.
- **A held name blocks everyone else for 30 days.** One account cannot squat many names this way: after its free change, it may change only once a month. Many accounts could, each holding one; making accounts is limited to five an hour from one address. Reclaiming names left unused is the owner's call.
- **Names are seen by strangers.** The legal and privacy review before any public test covers names alongside chat.
