# 0036: The server owns gold, loot and the stash

Date: 2026-10-04
Status: Accepted. Milestone E1 of the economy plan ([0035](0035-the-economy-plan.md)).

## Context

Phase 9 built a server that owned runs, claims, settlement and the stash, but the game only
called it for spending, so in practice a player's machine still decided everything they owned.
The economy plan put finishing that first, because a marketplace and shared parties mean
nothing while a client can hand itself items.

Wiring it up exposed four problems on the server:

- **It guessed what each floor held.** Every container was an urn and every body a catacomb
  skeleton, which was true of the first biome only.
- **Claims did not include the floor.** After descending, the second floor's sources answered
  with the first floor's items as "duplicates".
- **Gold did not exist on the server** at all.
- **Items carried into a run, used up, or thrown away** had no way to say so.

The game had one bug of its own: its retry keys were plain hex, which every server spending
route refuses as malformed. Nobody noticed, because the game only ever played offline.

## Decision

### The client declares the floor; the server keeps it and decides what it holds

The server issues each run a public **layout seed** alongside its secret one. The client builds
each floor from the layout seed, as before, then declares what is on it (`POST
/v1/runs/:id/floor`): its containers by loot table, its creatures by id, its piles of gold, in
the order it built them. Each container, body and pile is told its place in that list.

The server checks the declaration against limits **exported from the game**
(`export_schemas.gd` → `floors.json`):

- the containers and creatures the biome has;
- the most of each container, and of all of them together, a floor of the biome holds (sixty
  generated floors, with fifteen percent headroom);
- the most bodies and gold piles.

A floor over any limit is refused, and a declared floor is fixed. Claims (`/claims`) name an
index in it, and a database trigger refuses one that names no declared source. What each source
holds, items and gold alike, is rolled only by the server from the run's secret seed, exactly
as the game's own formulas roll it, so declaring a floor reveals nothing.

This keeps the rule that the server never runs a second copy of the dungeon generator. The cost
is written into the threat model as **T5a**: a modified client can declare a floor at its
biome's ceiling. That gain is bounded, of the same kind as the existing T5, and both close when
the server simulates the dungeon in Phase 11.

### Claims belong to a floor

Claims, and the items they mint, are keyed by run, floor and index. Each claim stores the gold
it yielded, so asking again answers with the same amount.

### Gold lives on the server

`gold_wallets` holds the balance, and `gold_entries` is an append-only record of every change,
which the service may insert into and never update or delete. Retries are idempotent through
keys.

- **From runs:** a claim's gold goes into the run's purse. Settlement banks the purse through
  the gate, or under a relic that saves the run, keyed by the run so it banks once. A death or
  walking away takes it.
- **The quartermaster** sells and buys back on the server (`/v1/store/buy`, `/v1/store/sell`),
  with the game's prices and resale rules ported rule for rule from `store.json`.
- Gold never touches the token: a test proves buying writes no ledger row.

### What a player carries, uses and throws away

- `POST /v1/runs` takes `carry`: stash items moved into the run, every one or none, only the
  player's own.
- `/runs/:id/use` reports something used up: a draught, a rope, a key. It cannot come home.
- `/stash/discard` throws a stash item away.

Nothing is erased; each moves to `lost`, keeping the server's no-delete rule.

### One of a kind on the server too

`unique` is exported, and the server rolls a unique item whole, at its best and plain, as the
game does ([0032](0032-the-ancient-city-remembers.md)).

### The game

A new `Online` autoload signs in at launch when `DESCENT_API_URL` is set. It uses a kept
refresh token, or registers the machine as a device, and hands spending to the server.

- **At camp:** the stash and gold come from the server. Buying, selling and throwing away go
  through it. Starting a run carries the packed gear out of the server's stash, sets the safe
  box, then sends the stash's new arrangement.
- **On a floor:** the floor declares itself on arriving. Opening an urn, crate, piece of
  furniture, body or gold pile claims from the server and shows only what it answers.
- **Endings:** descending, extracting, dying and abandoning all go through the server.

With no address set, everything is offline exactly as before, and the whole test suite runs
that way.

## Consequences

- **What comes home online:** what a claim made counts as carried, so loot left on the floor
  and gold scattered but never picked up still come home online. That is worth only time, and
  it is recorded as T5b.
- **Wear online:** an item's wear during a run is not reported, so the server's condition is
  the condition it was found or bought at.
- **Lore online:** discoveries stay on this machine; moving the chronicle to the server is E1c.
- **Debug start floors:** `--start-floor` is offline only; the server's runs start at floor
  one.
- **Local online play:** run the service and record an entry holding with `npm run
  dev:grant`, which refuses anything but a local server. `tools/online_smoke.tscn` plays a run
  through the game's own code against it, end to end.
