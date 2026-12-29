# Implementation Roadmap for Claude

## Phase 0: Project foundation

Create the Godot project under `game/`, repository hygiene, input map, test framework, formatting, folder structure, and a boot scene. Add a deterministic test command and document it.

Acceptance: clean clone opens, tests run, boot scene launches, no secrets are committed.

## Phase 1: Player controller

Implement eight direction movement, acceleration, collision, stamina, sprinting, dodging, facing, interaction targeting, and placeholder animation states.

Acceptance: movement feels deliberate at stable frame rates and stamina rules have unit tests.

## Phase 2: Darkness and visibility

Implement dynamic lights, wall and door occlusion, corridor falloff, current visibility, explored memory, and debug visualization.

Acceptance: an unlit adjacent room is black; closed doors block vision; a long corridor disappears past light range; removing a torch immediately hides live information.

## Phase 3: Rooms and procedural floor

Build at least three handcrafted room templates and connect them through a seeded graph generator. Add doors, one locked route, one trap, spawn points, and reachable extraction.

Acceptance: one hundred generated seeds pass connectivity and extraction reachability tests.

## Phase 4: Combat and enemies

Add melee hitboxes, blocking, stagger, damage types, death, lootable corpses, and three skeleton variants. Enemy perception must depend on light, sound, and line of sight.

Acceptance: the player can fight, disengage through a door, and use darkness without enemies receiving impossible information.

## Phase 5: Items and inventory

Add four weapon definitions, two armor sets, one accessory, limited grid inventory, weight, equipment, rarity, affixes, condition, and loot tables.

Acceptance: item generation is deterministic by seed; invalid affix combinations cannot roll; inventory placement and weight are tested.

## Phase 6: Run, extraction, and stash

Add run creation, entry loadout, death loss, extraction, persistent stash, save versioning, and recovery from interrupted saves.

Acceptance: extracted loot persists; dead players do not retain unsecured carried loot; duplicate extraction cannot duplicate items.

## Phase 7: Organ prototype

Add one rare vision organ with a meaningful advantage and disadvantage. Implement installation in a safe test interface using local currency.

Acceptance: the organ changes darkness behavior through a data driven effect and can be removed without corrupting saves.

## Phase 8: Local economy simulation

Implement the EconomyProvider interface, mock token balances, immutable local ledger, crafting or repair sink, transaction IDs, and tests for duplicate requests.

Acceptance: the vertical slice is fully playable without a wallet or network.

## Phase 9: Authoritative service — complete, and the game uses it, 4 October 2026

Create the backend, PostgreSQL schema, authentication, authoritative stash, run settlement, immutable ledger, queues, and observability.

Acceptance: the client cannot manufacture loot or alter its own balance. **Met by the service**, and written out as attacks in `services/game-api/test/cheat.test.ts`, every one of which must fail.

**True of the game since E1** ([0036](decisions/0036-the-server-owns-gold-loot-and-the-stash.md)). With `DESCENT_API_URL` set, the game signs in with a device account and the server owns runs, loot, gold and the stash; the client declares each floor and the server decides what it holds. With no address everything stays offline, which is how both test suites run.

The economy plan ([0035](decisions/0035-the-economy-plan.md)) followed on the same service: contracts (E2), the crucible (E3), binding, dyes and the repair split (E4), the economy simulation (E5) and its retune (E6), the Night Market (E7) and price history with no trading between one player's accounts (E8), and the re-roll bench ([0045](decisions/0045-the-reroll-bench.md)).

Built in five stages: 9a client prerequisites and two live bugs, 9b the service foundation and the repository's first CI, 9c the authoritative economy, 9d items, runs, settlement, the sinks and the client's asynchronous provider, 9e rate limits, `docs/THREAT_MODEL.md`, the cheat suite and a k6 load test to 2,000 concurrent.

Decisions taken along the way: [0012](decisions/0012-the-account-id-comes-from-the-session.md), [0013](decisions/0013-one-hard-capped-currency-and-a-closed-loop.md), [0014](decisions/0014-a-wallet-holding-buys-entry-and-two-re-rolls-an-item.md), [0015](decisions/0015-spending-is-asynchronous-and-reading-is-not.md).

Not closed, deliberately: a modified client can still lie about its own run. It gains time, not value. Phase 11.

## Phase 10: the token on chain

**Moved to Solana, 29 December 2026** ([0075](decisions/0075-the-token-moves-to-solana.md)). The [Solana plan](SOLANA_PLAN.md), S1 to S8, replaces 10b and rebuilds the chain-facing parts of the rest. What follows is the record of the Robinhood Chain build.

Create Foundry contracts from reviewed libraries, deploy an ERC 20 test token to Robinhood Chain Testnet, implement wallet challenge login, deposit indexing, withdrawals, reconciliation, and testnet explorer links.

Acceptance: deposits and withdrawals reconcile exactly once, secrets remain server side, and all contract tests pass.

**Planned, 6 October 2026:** [PHASE_10_PLAN.md](PHASE_10_PLAN.md), in seven milestones (10a to 10g). The owner settled its four decisions the same day.

**Built and tested on a local chain, by 7 October 2026:**
- 10a, the token and the vault ([0046](decisions/0046-the-token-and-the-vault.md));
- 10c, wallet sign-in ([0047](decisions/0047-wallet-sign-in.md));
- 10d, the deposit indexer ([0048](decisions/0048-the-deposit-indexer.md));
- 10e, withdrawals and the signer ([0049](decisions/0049-withdrawals-and-the-signer.md));
- 10f, burns settled on chain and reconciliation ([0050](decisions/0050-burns-and-reconciliation.md));
- 10g, the game's vault page ([0051](decisions/0051-the-vault-page.md)).

The deployment (10b) never ran, and is cancelled.

## Phase 11: Multiplayer foundation

Only after the single player loop is stable, add server authoritative movement, combat, party state, instancing, reconnect handling, and abuse protections.

**Planned, 7 October 2026:** [PHASE_11_PLAN.md](PHASE_11_PLAN.md), in eight milestones (11a to 11h). It adds the owner's asks of that day: usernames, parties formed in the dungeon, betrayal, red and purple skulls, proximity text and voice chat, and matchmaking for a small population. The owner settled its four decisions the same day: rolling instances, red skulls for unprovoked kills only, voice through the game's own servers, and parties of three.

**Built, by 8 October 2026:**
- 11a, usernames ([0052](decisions/0052-usernames.md));
- 11b, the instance server ([0053](decisions/0053-the-instance-server.md));
- 11c, matchmaking and instances ([0054](decisions/0054-matchmaking-and-instances.md));
- 11d, combat, creatures and settlement on the server ([0055](decisions/0055-combat-creatures-and-settlement-on-the-server.md)), which closes the hole Phase 9 left open: a modified client can no longer lie about its own run;
- 11e, parties and skulls ([0056](decisions/0056-parties-and-skulls.md));
- 11f, proximity text chat ([0057](decisions/0057-talking-in-the-dark.md));
- 11g, proximity voice ([0058](decisions/0058-voices-in-the-dark.md));
- 11h, hardening ([0059](decisions/0059-hardening-the-instance.md)).

Acceptance met on this machine. Eighteen players hold an instance at thirty ticks a second on four cores, with thin headroom; the options for more are in decision 0059. Each decision from 0055 to 0059 lists questions for the owner.

## Phase 12: Content and polish

Expand rooms, biomes, weapons, sets, monsters, organs, audio, effects, onboarding, accessibility, performance, telemetry, balancing, and marketplace UX.

**Planned, 8 October 2026:** [PHASE_12_PLAN.md](PHASE_12_PLAN.md), in twelve milestones (12a to 12l), with five decisions for the owner. The owner settled them the same day, taking every recommendation:
- telemetry opt-in, to our own service, for ninety days;
- the visibility polygon in native code;
- arrows and bolts as items;
- one utility focus with no damage spells;
- three hidden floors past the fourth.

**Built, 8 October 2026:**
- 12a, the first descent ([0060](decisions/0060-the-first-descent.md)): ten first lessons, each told once at the moment it matters and never of anything the dark hides, offline and online, and a HOW TO PLAY page in the menu.
- 12c, telemetry and crash reports ([0063](decisions/0063-telemetry-and-crash-reports.md)), built as part of the beta track below.

### The beta track

The owner asked on 8 October 2026 for what a closed beta needs, ahead of the rest of Phase 12. **Built and rehearsed the same day:**
- B1, builds for players ([0061](decisions/0061-builds-for-players.md)): Windows and Linux builds from one script, the server's address beside the build, and old builds refused;
- B2, hosting ([0062](decisions/0062-hosting-the-beta.md)): the whole beta on one server in Docker, with HTTPS, backups, instance servers from the exported game, and a `beta` environment as strict as testnet;
- 12c, telemetry and crash reports ([0063](decisions/0063-telemetry-and-crash-reports.md)): opt-in, to our own service, for ninety days;
- B3, the door ([0064](decisions/0064-the-beta-door.md)): invite codes, terms with an age, draft pages, suspensions and the operator's command;
- B4, the dress rehearsal ([0065](decisions/0065-the-dress-rehearsal.md)): 25 checks across the whole beta, all passed.

Launching it waits on the owner: a server, a domain, the pages' blanks, and the three choices in decision 0064. [BETA_LAUNCH.md](BETA_LAUNCH.md) is the runbook.

## Phase 13: Production review

Complete security audits, threat modeling, economy simulation, legal review, privacy review, load tests, rollback plans, multisignature controls, and launch checklists before any mainnet or real value release.

