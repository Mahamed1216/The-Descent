# 0053: The instance server

Date: 2026-10-07
Status: Accepted. Milestone 11b of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested** on this machine: a headless instance server, scripted players and a windowed client.
- **Not yet:** creatures, loot, traps and the ways out on the server (11d); matchmaking, entrances far apart and reconnecting (11c).

## Context

Phase 11 puts up to eighteen players on one floor. The plan's acceptance for 11b: two clients on one floor, with movement and doors decided by the server and no felt delay; each client receives only what it can see, so a modified client finds nothing hidden.

CLAUDE.md's first visual rule is that darkness conceals information. Offline, the game holds the whole floor and only the screen is dark; online, a client holding the whole floor would be a wallhack waiting to be written. So the darkness has to be kept on the server, not drawn over a copy.

## Decision

### The instance server

The game itself, run headless: `res://src/scenes/net/instance_server.tscn`.
- **Arguments:** `--instance=<id> --seed=<n> [--floor=1] [--port=7777] [--lights=off]`.
- **The secret:** the ticket secret comes from `DESCENT_INSTANCE_SECRET`. Without it, or with one shorter than 32 bytes, the server will not start.
- **What it builds:** `FloorBuilder.build_for_instance`: the walls, pits and furniture, the doors, and the lamps burning in the rooms. Nothing a run puts there yet: no creature, loot, trap or way out, which 11d brings.
- **Transport:** ENet over UDP, at most eighteen players.
  - A player is let in only through Godot's own authentication step, before anything else crosses. Until their ticket is checked they can send nothing at all, Netfox's traffic included.
  - Relaying between clients is turned off, so no player's machine can speak to another's.

### Tickets

A ticket is `base64url(payload).base64url(HMAC-SHA256(secret, payload text))`. The payload names the account, the username, the party, the instance, when the ticket was signed and when it expires.

The server checks:
- the signature, compared in constant time;
- that the ticket is for this instance;
- that it is not expired, and was not signed more than thirty seconds in the future;
- that it lasts ten minutes at most, however it was signed;
- that the account is not already inside, and that the instance is not full.

**Who mints them:** the service will, in 11c, when it matches players to an instance. Until then the development tools mint them under a secret made fresh for each run. The smoke test mints its tickets in Node, as the service will, and the Godot side accepts them, so both ends are proven to agree.

### Movement: Netfox

**The dependency:** Netfox 1.35.3, MIT, vendored in `game/addons/netfox` and `netfox.internals`. It is the plan's choice: prediction and reconciliation for server-decided movement, which would take months to write and prove. Its clock runs only once the game has a real server or client connection, so the offline game is untouched; the floor and menu tests pass with it loaded.

**`NetDelver`** is a player's delver online.
- It moves only in Netfox's rollback tick, by `DelverStep`. That step is the offline delver's own rules (`MovementSolver`, `StaminaPool`, `Facing`), apart from both machines so the server and the player's machine run exactly the same thing.
- **Its input** carries levels, not presses: where the player steers, whether sprint is held, whether the torch should burn. A lost packet costs a tick of lateness, never a missed or doubled press.
- **Nothing in the input is trusted:**
  - steering longer than one unit is cut to one, and steering that is not a number is none;
  - sprinting needs stamina whatever the input says;
  - Netfox drops input for anything the sender does not own, and takes state only from the server.
- **The player's own machine** runs the same tick ahead of the server's answer, and winds back to it when it arrives.
- **Who hears of it:** its state goes to the server and its own player only, through Netfox's visibility filter, and its input to the server only.
- Delvers do not collide with each other in 11b.

### Sight: what each player is told

The server keeps a `SightLedger` for each player. It holds a `VisionField` for line of sight and light, and an `ExploredMap` for what has been seen, both the game's own, used exactly as offline. Each player is told what their ledger says and nothing else:

- **Ground, a tile at a time, once seen:** lit, or within eyes that need no light. A wall is shown with the ground beside it, since a wall is seen from the room it faces. A dark room across a doorway shows nothing.
  - **The rest stays on the server:** the floor's seed and plan never leave it. The welcome tells a player only their peer, where they stand, their name, the floor, the biome and the tile size.
  - **Checked against a real floor:** fed every tile of a real floor, the client rebuilds the floor exactly.
- **Lasting things, shown once seen and remembered:** doors, lamps and furniture.
  - A door is told again only when it is seen again, so a door shut while nobody looked is still remembered open.
  - A lamp is seen by what it lights, not only by its flame.
- **Passing things, only while seen:** other players, and the torches they carry. They are told on every look while in sight, so a lost word is soon made good, and are taken away the moment they are not.

**A player's own glow shows nobody else anything.** Offline, the faint glow around a delver is a light, so creatures can notice them in it. Counted that way for players, it would show everyone in line of sight across any dark room, and darkness would never hide a player. So online a player sees another only by light from a torch, a lamp or a brazier, that player's own torch included, or within their own dark sight. This is a gameplay call the owner may reverse; it is one line in the server.

**How often:** a player is told what they see every second network tick, fifteen times a second. What they see is taken into memory after each half-tile step, whenever a door or wall changes, and four times a second besides, for torches that move.

### The player's machine

`OnlineFloor` (`res://src/scenes/net/online_floor.tscn`) joins with a ticket, through `InstanceLink`.
- **Matching paths:** its root is named `Instance` and its nodes stand where the server's do, so Netfox's and the feed's calls find them.
- **The known floor:** `KnownStone` builds collision and sight lines from the tiles shown, a room's cell at a time, and builds a piece again at most five times a second.
- **What is in sight:** `SeenThings` turns everything shown into the floor's own nodes: a `Door`, a brazier or a `WallSconce`, a piece of furniture, another player as a `RemoteDelver`. So the player's predicted steps collide with them, their light reaches the player's darkness, and the 3D view draws them as offline, with nothing written twice. Furniture is loaded only from the game's props, by a plain name, and a value of the wrong type is ignored.
- **Other players** are drawn four network ticks behind the server's newest word, so they move smoothly between words.
- **The darkness** on screen is worked out on the machine from what it knows, by the offline rules. The 3D view grows its stone a piece at a time with `WorldView.show_piece`.
- **Doors:** the interact key asks the server. The server opens or shuts a door the player was shown, if they are within reach (a little more than offline, for where the player's machine has already moved them), and tells them why not otherwise.
- **For now** the game joins from the command line: `--join=host:port --ticket=...`, or `DESCENT_JOIN` and `DESCENT_TICKET`. A development build also takes `--steps` and `--capture`. In 11c, matchmaking hands the game both.

## Tests

| Suite | What it covers |
|---|---|
| `instance_ticket_test.gd` (6) | A signed ticket lets its account in. Refused: another instance, out of time, signed in the future, lasting too long, changed after signing, signed under another secret, not a ticket at all, a short secret. base64url both ways |
| `known_ground_test.gd` (5) | Tiles taken in once, each changed piece said once; blocks merged into one rectangle and an L into two; kinds kept apart; pieces below zero; a whole real floor rebuilt from its tiles, tile for tile, in a tenth as many rectangles |
| `sight_ledger_test.gd` (6) | In the dark nothing of another player is told; lit and in sight they appear and out of sight vanish; a shut door hides a lit room; a door remembered as last seen and told again only when seen; ground told once with the walls beside it; a lamp seen by what it lights |
| `delver_step_test.gd` (5) | Steering however long is no faster than a sprint; steering that is not a number is none; sprinting spends stamina and an exhausted delver cannot; facing; stamina kept and put back exactly |
| `online_floor_parts_test.gd` (5) | Shown walls block sight, and a piece shown more is built again with nothing left behind; a door that blocks sight until seen open; lamps and furniture; nothing loaded or trusted beyond what it may be; another player comes and goes, and a late word is ignored |

**The smoke test, `node game/tools/instance_smoke.mjs`,** starts a server with the floor's lamps out, and scripted players (`tools/instance_probe.tscn`):
- two players come in together with torches lit and see each other;
- both put their torches out and lose each other, and are told nothing of each other in the dark;
- lit again, one sprints with steering fifty times too long, and the other, measuring from the server's own reports, sees it go no faster than a sprint (186 px/s against a cap of 185.6);
- the server answers its request for a door;
- a third player with a forged ticket is never let in;
- the game itself, headless, comes in after the dark, walks its steps, asks for a door and leaves cleanly;
- no process prints a script error.

The smoke test also runs in CI, after the GdUnit suite.

**Deliberate breaks:** six were made and each was caught:
- the ledger seeing players in the dark;
- the server lending players each other's glows;
- steering that is not a number let through;
- the server trusting the steering's length;
- tickets not checking their signature;
- the known stone leaving old sight lines behind.

A break to the steering's own clamp was not caught by a test, because `MovementSolver` clamps steering itself; it is a second guard, not a gap.

**The captures:** `node game/tools/dev_instance.mjs --capture=<folder>` ran a windowed client with steps against a server, with a scripted second player. The pictures were reviewed:
- the brazier-lit entrance room in 3D, both players drawn as their models;
- the stone growing as it was seen, and black where it was not;
- a wall corner cutting sight;
- the player's own torch put out, leaving the other player visible in the brazier's light.

## Consequences

- **The client knows only what it has seen.** An unseen wall is not there to walk into, so walking into one in the dark is corrected a moment late. That is rare, and it is the price of not knowing the floor.
- **Remembered things can be stale:** a door seen open stays remembered open until it is seen again. That is honest, and it is how memory works.
- **Load is unmeasured past a few players.** Each player's sight is worked out fifteen times a second. 11h measures eighteen players an instance.
- **Dark sight does not adapt online yet.** Offline, eyes adjust in the dark over a couple of seconds. Online, every player sees only their glow in darkness, until the server keeps each player's adaptation, which is a small addition.
- **Leaving is leaving.** There is no reconnecting yet (11c), and a run is not settled online yet (11d).
- **The offline game is unchanged.** Netfox is loaded and idle, and the floor builder, vision controller, stamina and 3D view gained additions only.
