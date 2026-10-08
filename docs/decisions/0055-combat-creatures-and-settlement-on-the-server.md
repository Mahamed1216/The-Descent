# 0055: Combat, creatures and settlement on the server

Date: 2026-10-07
Status: Accepted. Milestone 11d of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested** on this machine, end to end: the service, instance servers and scripted players, and the game itself, windowed, drawing an instance in 3D.
- **Closes T5 and T5a** for online play: a player's machine no longer says what a floor held, what it opened, or how its run ended.

## Context

The plan's acceptance for 11d:
- the server decides PvE and PvP;
- it settles extraction, death and loot;
- T5 and T5a are closed;
- every kill is attributed.

Until now an online run was simulated by the player's own machine. The machine:
- built the floor and declared what it held (decision 0036);
- opened sources when it said they were opened;
- settled the run as it said the run ended.

The service bounded all of that, but could not know any of it (T5 and T5a). The instance server of decisions 0053 and 0054 ran movement, doors and sight, and nothing else.

## Decision

### The game's rules run on the instance server

- **The floor** is built as offline, with everything the rules act on:
  - walls, doors and lights;
  - traps, urns, chests, gold and keys;
  - creatures;
  - the gate out and the stairs down.

  Each floor ([`InstanceFloor`](../../game/src/scenes/net/instance_floor.gd)) has its own light and sight and its own noise bus. It names them on its root, and `VisibilityController.find` and `NoiseBus.find` now look there first, so a floor sees and hears only itself.
- **Floors share one physics world.** They are kept apart by standing in slots 65,536 pixels apart. The stairs move a delver to the next floor, which is built when the first delver comes down to it. A floor's creatures, traps and doors run only while somebody is on it.
- **Creatures** are the game's own `Enemy`:
  - Each is offered every living delver on its floor. Each look, it tries the nearest one its own sight rule (`Sight.can_see`) lets it see; seeing none, it goes on looking for the last.
  - Nothing is decided by where a delver really is, as the rule in `enemy.gd` requires.
- **Combat** is the offline rules:
  - a tap is the weapon's light swing and a hold its heavy one;
  - a guard slows and blocks, and parries at the start of its raise;
  - a dodge is a committed burst bought with stamina;
  - a parried swing staggers whoever swung it.

  [`DelverActions`](../../game/src/scenes/net/delver_actions.gd) keeps swing, guard and dodge as Netfox rollback state, so a player feels them at once on their own machine.
- **Blows.** Where a blow lands, and what it does, the server alone decides. Each swing is landed once, by its swing number, after the tick loop, through the same `Combatant` as offline. Friendly fire is on.
- **Server decisions that change movement.** A guard that cost stamina, a stagger and a death are written down against the tick they happened on. They are applied inside that tick's rollback, on the server and on the player's machine alike. Changing rollback state outside the loop would have been overwritten: Netfox restores each tick's recorded state before running it.
- **What gear does** ([`LoadoutEffects`](../../game/src/domain/items/loadout_effects.gd)) is worked out in one place: weapon, shield, light, speed, stamina cost, noise and resistances. `Equipment` offline and the delver online both use it.

### What each player is shown

The sight ledger (decision 0053) learned the new kinds: creatures, urns and chests, gold, items, keys, traps, the gate, the stairs, and remains.
- **A creature** is a passing thing while it lives and a lasting one once it dies: its body is remembered where it fell.
- **A creature written to be a shadow until near,** or one hanging from the ceiling, is shown only within that distance, however well lit.
- **Eyes in the dark** follow the offline glint rule. They are shown only for a creature that has noticed something, within 384 pixels, in line of sight, and whose body is not seen. They give where its eyes are and their colour; nothing of what it is.
- **What is taken** is shown gone to whoever next sees where it lay. Whoever remembers it goes on remembering it until they look again, as with a door.

### Loot: the service rolls it, the floor holds it

- **Every source's contents are rolled by the service.** It uses the instance's own loot seed, `instances.loot_seed`, which nothing outside the service ever sees, not even the instance server. The instance server tells the service the floor as built (checked against the biome's limits, as a declared floor was), then which source a player opened.
  - Sources are opened once, by the first to reach them.
  - What a source held is minted lying on the floor (`items.location = 'floor'`, `dropped_in`) and laid round it, as offline.
- **Picking up.** The server checks reach and that the bag has room, by the game's own grid. The service then moves the item into the picker's run, and it is theirs.
  - A bound item never changes hands.
  - Gold tipped out of a source is a pile anybody may take, once. A pile of the floor's own is opened by whoever reaches it.
  - Reagents are counted into the opener's run, as before.
- **What a player carries** is the server's ([`DelverPack`](../../game/src/domain/net/delver_pack.gd)): bag, worn and safe box, in the game's own classes.
  - The player's machine keeps a copy to show in the pack screen, which works as offline. When the pack shuts, the machine proposes the arrangement.
  - The server takes it only if it holds exactly what is carried and every piece fits, by the same grids and slots, as the stash is checked.
  - Putting something down lays it at the player's feet. A draught is drunk on the server.
- **Issued items** exist only in the instance and never come home: the draught every run is issued, and the sword and torch of a player who packed nothing.

### How a run ends, and who caused it

- **PLAY opens the run with the seat,** in one transaction, carrying the packed bag and safe box out of the stash. A seat never exists without its run.
- **The gate:** the run is settled as extracted, and everything carried goes home.
- **A death** is settled by the instance server, with whoever or whatever caused it:
  - a player (by the account in the last blow's source);
  - a creature;
  - a trap.

  Then:
  - the safe box goes home;
  - a relic protects the rest;
  - a bound item goes home broken;
  - everything else at risk lies where the player fell, as remains anybody may search.
- **Walking away** (leaving, or a hold running out) is a death caused by nothing.
- **Every death is recorded** in `instance_kills`: victim, killer or creature, cause, depth, and flags for unprovoked and betrayal that 11e will set.
- **Insurance pays when the instance ends,** not at the death. An insured item that fell and that nobody took goes home under its cover. One somebody took is theirs, and its policy records that another looted it, which decision 0006 anticipated.
- **When an instance ends,** whatever it left open is settled:
  - a run whose player came in is abandoned;
  - a run whose player never came in (a failed start, or a ticket that ran out) is **cancelled**, a new run state, and its gear goes home as if never packed;
  - items nobody took are lost, insured ones excepted.

### The player's machine

- **The online floor** shows:
  - the run's hud (health as the server says, stamina, the belt, gold);
  - the pack;
  - the prompt for whatever is in reach.

  Using anything is asked of the server.
- **The end of a run** puts what it came to on screen, then returns the player to the camp, with the stash read back from the service.
- **What the server shows** becomes the game's own nodes, as for doors and props in decision 0053:
  - urns, chests, gold, items, keys, traps, the gate and the stairs, each made inert so nothing here springs or rolls;
  - creatures, eyes and remains as mirrors ([`RemoteCreature`](../../game/src/scenes/net/remote_creature.gd), [`RemoteEyes`](../../game/src/scenes/net/remote_eyes.gd), [`RemoteRemains`](../../game/src/scenes/net/remote_remains.gd)) that the 3D view draws as it draws them offline.
- **The camp's descent online now goes into an instance,** carrying what was packed.

### The client-driven path is retired

- **The game** no longer has the online path in which its machine declared a floor, claimed sources and settled the run. The code is gone, along with `tools/online_smoke.gd`.
- **The service** refuses those routes (`410 played_in_instances`). They are allowed only where `ALLOW_CLIENT_RUNS=1` says so locally, and the test suites, which use them to test what settlement decides. A testnet server refuses to start with it.

This is what closes T5 and T5a.

### Test hooks

An instance server started with `--test-hooks` lets a test player be stood beside the nearest thing of a kind, so a smoke test can reach a chest, a creature or the gate without walking a maze. The service passes the flag only where `INSTANCE_TEST_HOOKS=1` says so, and a testnet server refuses to start with it.

## Not online yet

Listed so that nothing is assumed:
- climbing out on a rope;
- lock-on;
- belt items other than draughts;
- the climbs, rifts, gloom and inscriptions of the deeper biomes;
- creatures cutting gold from a purse;
- breaking a chest with a weapon;
- webs slowing a delver;
- an organ's effects on the body (its effects on sight do apply);
- names written over loot.

Each is a later piece of work, not a rule given up.

## For the owner

1. **A dead player's gold is lost, not dropped.** Decision 0035 never trades gold, and gold dropped for another to take would be gold passed between accounts. Dropping it is the alternative, if the owner wants purses worth killing for.
2. **Looting a dead player moves items between accounts.** A player could pass gear from one of their own accounts to another by dying with it. The Night Market's related-account rule (decision 0044) does not cover a death. A pick-up of a related account's drop could be refused or flagged; that is the owner's call.
3. **A held player can be killed.** Nothing pauses, as the bible rules: a delver whose connection dropped stands where it was, and a creature or a player may kill it.
4. **Insurance now pays when the instance ends,** since only then is it known that nobody took the item.

## Tests

| Suite | What it covers |
|---|---|
| `instance_runs.test.ts` (18) | PLAY carries packed gear and the safe box, refuses gear not in the stash with nothing written, and refuses a safe box over four cells; a player still in an instance gets the same run back; a failed start and a lapsed ticket cancel the run and send the gear home; only the instance credential opens anything, and nothing once the instance is over; the floor kept once and checked against its biome; a source opened by the first only, its loot on the floor; picking up moves ownership, once; gold piles; bound items cannot be put down; the gate brings everything home; a death leaves the floor its forfeit, the safe box going home, the killer named; creatures and walking away recorded; insurance at the instance's end, looted or not; an instance's end abandoning a run whose player came in and cancelling one whose did not; a deployed server refusing client-driven runs |
| `instances.test.ts` (12) | Unchanged, on the new schema |
| `delver_actions_test.gd` (6) | Tap and hold, once each; a swing slows and drops the guard; no stamina, no swing; a dodge once a press, with its cooldown; a stagger cancels everything; unarmed, nothing swings |
| `delver_pack_test.gd` (5) | Made from the service's loadout with the run's supplies; empty-handed means armed and lit by the run; arrangements taken only if whole and fitting, every refusal leaving the pack as it was; take and put down; the gear's effects |
| `sight_ledger_test.gd` (+3) | A shadow seen only near; eyes only of a creature that noticed, near, in sight and unseen; a fallen creature remembered |
| `instance_floor_test.gd` (4) | The floor holds what the rules act on; sources in the service's order; floors in slots apart, each seeing by its own walls; what is taken seen gone |

**The instance smoke, `node game/tools/instance_smoke.mjs`,** now runs a second instance, lit, with test hooks and no service behind it:
- a player strikes another down;
- the death is put down to the player who struck the last blow;
- the killer sees the remains, searches them, and picks up what they held;
- a player fights a creature, and both are hurt;
- a player leaves through the gate;
- a player goes down the stairs and is shown the second floor;
- neither instance prints a script error.

**The play smoke, `node game/tools/play_smoke.mjs`,** now also runs against the real service:
- a player goes down carrying a sword from the stash, opens a chest the service rolls, and leaves through the gate; the sword comes home;
- a player goes down with an insured ring and walks away at once. The ring lies on the floor, the service records the run as abandoned, and when the instance ends nobody has taken it, so it goes home.

**The game, windowed,** was run against a local instance and its pictures checked: the 3D view draws the server's skeletons and the run's hud.

**Deliberate breaks:** nine were made and each was caught. Five were in the service:
- a second player opening a source;
- a death losing its forfeit instead of leaving it;
- a deployed server taking client-driven runs;
- insurance paying for an item somebody took;
- a run whose player never came in being abandoned.

Four were in the game:
- a tap swinging heavy;
- an arrangement leaving something out;
- eyes glinting through a wall;
- a shadow creature seen from afar.

## Consequences

- **Online, the whole game is the server's.** The worst a modified client can do is send input, and input is checked: steering clamped, stamina spent, reach measured, the bag's room counted.
- **The single-player game is unchanged offline,** and its tests (1,908 before 11d) still pass.
- **The instance server now does real work for each player:** creatures sensing several delvers, a sight ledger with many more things, and service calls on every opening and pick-up. How many players and instances a machine carries is 11h's measurement.
