# 0054: Matchmaking and instances

Date: 2026-10-07
Status: Accepted. Milestone 11c of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested** on this machine, end to end: the service, its local launcher, instance servers and scripted players.
- **Not yet:** parties formed by invitation (11e). Until then every player is a party of one, and the matchmaking already places whole parties.

## Context

The owner chose rolling instances on 7 October 2026:
- PLAY seats a player at once, in an instance still taking parties, or in a new one;
- an instance takes parties for its first four minutes, up to six of them;
- nobody ever waits for anybody.

The plan's acceptance for 11c:
- rolling instances as decided;
- six entrances far apart;
- parties queue together;
- an account without a name is asked for one before it queues;
- a dropped player reconnects within 90 seconds.

Decision 0053 built the instance server and its tickets; until now, nothing issued tickets or started instance servers.

## Decision

### PLAY

`POST /v1/play` seats a signed-in player and answers where to go and the ticket that lets them in: `{instance_id, host, port, ticket, rejoining}`. It never says how many are inside, since that uncertainty is the point.

- **Gated as a run is.** The entry holding is checked, after reading the wallet again if the reading is stale (decision 0014). An account with no name is refused with `needs_name`, because other players see it, and the game then opens the naming step.
- **The decision.** It is made under a database advisory lock, so two players asking at once never start two instances where one would do, and never overfill one:
  1. A player still holding a seat (arrived, dropped, or given a ticket within the last two and a half minutes) gets that instance back, with a fresh ticket.
  2. Otherwise the player joins the instance with the most parties among those still taking parties: started, inside its window, with fewer than six. Instances fill rather than spread.
  3. Otherwise a new instance is started for them, and the next players who press PLAY join it while it starts.
- **Seats.** One account holds at most one live seat, enforced by a unique index. Seats move through assigned, in, dropped and gone, as the instance server reports.
- **Tickets** are minted as decision 0053 describes, under `INSTANCE_TICKET_SECRET`, and last two minutes. The smoke test proves the service's tickets are the ones the instance servers accept.

### Starting instances

A `Launcher` interface stands between matchmaking and how an instance server comes to exist.

- **The local launcher** starts the game headless as a child process. The ticket secret and the instance's own credential go in the child's environment, never on its command line. It reserves a port from `INSTANCE_PORTS` and waits for the server to say it is listening. A server that never starts is ended, its seats let go, and the player told the way in is closed for now.
- **A host agent** for many machines can replace it behind the same interface; it is not built.
- **When the launcher stops:** a local launcher that has just started holds no instance, so instances left over from a previous service run are marked ended. Closing the service stops every instance server it started.

### The instance server's side

- **Entrances.** Six, chosen by `EntrancePicker`: the floor's own entrance, then each room farthest from those already chosen, in doors passed through. Never the way out, never the stairs down, and never a room reachable only through a locked door.
- **Arrivals.** Each party comes in at the free entrance farthest from the parties already inside, and its members share it, standing a little apart (`InstanceRoster`).
- **The window.** The instance server keeps its own window too, from `--window`. After it, it takes no new party. A held player may still come back, and a party already inside may still bring its own.
- **A dropped player is held.** Their delver stands where it was, unable to act, and others still see it. A fresh ticket within ninety seconds stands them up again exactly there, with their facing, stamina and torch, and shows them again everything they had seen. After ninety seconds they are gone, which is abandoning the run; 11d settles that as a death, as the bible rules.
- **Leaving on purpose** (Escape) tells the server first, so the player is let go at once rather than held.
- **The end.** Once its window has closed and nobody is in it or held, the instance reports that it is over and stops.
- **Reports.** The server tells the service what happens to each player (joined, dropped, rejoined, gone, ended) at `POST /v1/instances/:id/events`, under its own credential. That credential is a random token the service started it with and keeps only as a hash; nothing else can report for an instance.

### The game

- **The PARTY panel** shows three places, as the owner chose. While the game is online it offers ENTER THE DARK TOGETHER: a seat from the service, then the online floor.
  - An account without a name is taken straight to the naming step.
  - A refusal is said in plain words.
- **A lost connection** is tried again every few seconds for eighty: the service answers a held player with the same instance, so the player finds their delver again.
- **The solo descent from the camp stays as it was.** Online floors have no loot or creatures until 11d, so going down alone remains the default way to play until then.

## Tests

| Suite | What it covers |
|---|---|
| `instances.test.ts` (12) | Unavailable on a server with no instances; a name first; the first player starts an instance and the next joins it, with tickets the secret signed and no count of players or seed in the answer; no new party past the window or six parties; the fullest open instance first; a held player gets the same instance back, and a gone one is seated afresh; a seat never taken is let go; two players at once start one instance; an instance that will not start is ended; the entry rule; reports only under the instance's own credential; an instance ended by its report or by its server stopping |
| `entrance_picker_test.gd` (4) | Six entrances, the floor's own first, none the way out, the stairs or behind a lock; far apart; the same floor always the same; each party at the free one farthest from those inside |
| `instance_roster_test.gd` (4) | New parties only in the window and only six; each party an entrance of its own, shared by its members; held ninety seconds and let back after the window; over once shut and empty |
| `main_menu_test.gd` (+1) | Online, the party offers the way in once, whatever is pressed while the answer is awaited, and says what came of it; the way in fits the plate |

**The smoke test, `node game/tools/play_smoke.mjs`,** runs the real service with its local launcher and a thirty-second window, against the local database. It checks:
- a player without a name is asked for one;
- two players pressing PLAY together share an instance, at entrances thousands of pixels apart;
- one walks off, drops and asks again: they get the same instance back and stand exactly where they were held;
- the service heard the drop, the return and the leaving from the instance;
- after the window, the next player starts another instance;
- no player prints a script error.

**`instance_smoke.mjs` (decision 0053)** still passes, now with its two players as one party sharing an entrance.

**Deliberate breaks:** four were made and each was caught:
- matchmaking ignoring the window;
- reports taken without the credential;
- the roster never closing;
- a returning player not stood where they were held.

The last first went uncaught, because the player had not moved from their entrance before dropping. The smoke test now has them walk off first.

## Consequences

- **The first player into an empty game waits only for an instance to start,** a few seconds. Everyone else in the next four minutes walks straight in.
- **While players are few, most instances hold one party.** That is the PvE game as it plays today, as the plan said it would be.
- **The local launcher runs everything on one machine.** Many machines need a host agent, and reaching instance servers across the internet needs their UDP ports open. Both are deployment work, not built.
- **An instance server killed outright,** as when the service itself is, ends itself once its window has passed and it is empty. The service marks instances left from before as ended when it starts again.
- **Parties are of one until 11e,** but seats, entrances and tickets already carry a party, so inviting changes who is in a party, not how a party is placed.
