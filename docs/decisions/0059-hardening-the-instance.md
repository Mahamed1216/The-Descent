# 0059: Hardening the instance

Date: 2026-10-07
Status: Accepted. Milestone 11h of the [Phase 11 plan](../PHASE_11_PLAN.md), its last.
- **Built and tested** on this machine: the instance server under eighteen players, flooding, and a storm of reconnections.

## Context

The plan's acceptance for 11h: eighteen players an instance under load; reconnects, floods and impossible speeds handled; the threat model updated.

**The first load test failed badly.** It used eighteen networked players, six parties of three, walking, talking and speaking. At seventeen players:
- a tick loop took **half a second on average** against a budget of a thirty-third;
- the server ran at one frame a second;
- players' connections timed out, and fell from seventeen to three.

Measuring it showed why:
- **Sight:** working out what each player sees took 13 ms a look, 15 looks a second, for every player.
- **Creature sight:** a creature's check tested a line against every wall on the floor, thousands of them.
- **Rollback:** Netfox ran 5 to 12 past ticks a loop, because a slow loop makes inputs late, and late inputs make the next loop slower.

## Decision

### Requests are rationed, and a flooding machine is let go

Every request a player's machine can make of the instance server passes [`RpcGate`](../../game/src/domain/net/rpc_gate.gd) first. Each kind has an allowance, refilling each second up to a cap:

| Kind | Per second, at most at once |
|---|---|
| use, drop | 4, 8 |
| arrange, drink, answer | 2, 4 |
| leave, invite, leave the party | 1, 3 |
| say | 3, 5 |
| act (mute, block, report) | 2, 5 |
| voice | 80, 120 |

A request past its allowance is refused unread. A machine refused a hundred times in five seconds is **flooding**: the server lets it go, and holds its player as for any dropped connection.

The allowances are far past what anyone at the keys can ask for. Chat and voice keep their own rules underneath: a line a second, and sixty frames a second.

A connection let go is cut at once (ENet's `peer_disconnect_now`), so what it had still sent is dropped rather than each piece arriving for a peer the engine no longer knows. A few hundred such pieces at most may still arrive from the batch it was cut in; the engine notes each, and the load test counts them apart.

Found while doing this: `SceneMultiplayer.disconnect_peer` does not emit `peer_disconnected`, so a flooding machine let go that way would never have been held. The server now holds the player itself first.

### A fresh ticket takes a player's place

A player whose game crashed and started again comes back before the server knows the old connection is dead, and was refused as "already here".

- **Takeover.** A fresh, valid ticket for a player still connected now lets the old connection go, holds the player, and picks them up on the new one, where they stood.
- **Spare connections.** The server takes six connections past its eighteen players, so a full instance still has room for such a return.

Taking over is refused while the player is in the middle of something that must finish: arriving, falling, or already settled.

### Impossible speeds were already handled

A player's machine sends only what it asks for, and the server simulates every step itself ([`DelverStep`](../../game/src/domain/net/delver_step.gd), [`DelverActions`](../../game/src/scenes/net/delver_actions.gd)):
- steering longer than one unit is cut to one, and steering that is not a number is no steering;
- sprinting needs stamina;
- a dodge is bought once a press, whatever the count says, and waits on its cooldown.

These were tested by `delver_step_test.gd`, `delver_actions_test.gd`, and the instance smoke's sprint with steering fifty times too long. Nothing new was needed, so this milestone adds nothing here.

### Making eighteen fit

Every change keeps the darkness rule exactly as it was. Each was proven to by a test that checks the shortcut against the long way.

- **Sight skips what cannot be seen.** A look no longer asks about anything further than the viewer could see: a measurement is cheap where seeing is not. It no longer asks about a lasting thing already told and no different since, since either way nothing would be said of it. Things asked about fell from about 720 to 45 a look.
- **A still viewer keeps its polygon.** The polygon is made again only when the viewer moves, a wall changes, or how far they see does.
- **Looks run on every core.** Each player's look is gathered on the main thread, and taken on a worker thread with nothing shared but what it was handed.
- **Looks are spread over the ticks.** Each player looks on their own tick of every few, rather than everybody on one. Above eight players connected, every third tick rather than every second. What moves on a player's screen is drawn four ticks behind and still runs smooth. Something going dark goes from their screen at most a tick later.
- **A creature uses only the walls near it.** It asks its floor for the walls near it ([`VisibilityController.get_segments_near`](../../game/src/scenes/vision/visibility_controller.gd), from the floor's existing wall grid). It looks them up only when somebody is near enough to be seen or heard. Before, every check tested every wall on the floor.
- **The server's physics run at 30 steps a second**, as many as its network ticks. Creatures think and move on each, and at sixty they spent most of each second. The offline game keeps sixty.
- **ENet's throttle is off** (decision 0058), on both ends.

### Measuring it

- **The instance server reports its load** every ten seconds ([`InstanceLoad`](../../game/src/scenes/net/instance_load.gd)): players, connected, bots, ticks, passes and their mean and worst time, slow passes, frames, physics, rollbacks, and the parts of a look.
- **The load test** is [`tools/instance_load.mjs`](../../game/tools/instance_load.mjs).
  - **Bots.** Eighteen game processes on one machine measure the machine, so by default twelve of the players are the server's own bots ([`InstanceBots`](../../game/src/scenes/net/instance_bots.gd), test hooks only). The server simulates bots and looks for them exactly as for players, but tells them nothing. Six real players, connected over the network, walk, talk and speak beside them.
  - **Cores.** The server has half the machine's cores to itself; the players share the rest.
  - **All real.** `LOAD_BOTS=0` makes all eighteen real, for a machine with cores enough.
- **A sight benchmark**, [`tools/sight_bench.tscn`](../../game/tools/sight_bench.tscn), times looks with nothing else running.

## Results

The same load test, before and after, on this machine (8 logical cores, the server on 4). A pass's budget is one tick, 33.3 ms.

| | Before | After |
|---|---|---|
| Players connected at the end | 3 of 17 | 18 of 18 (6 real, 12 bots) |
| Ticks a second | catching up, uneven | 29.8 to 30.1 |
| Mean pass | 505 ms | 27 to 29 ms |
| A player's sight, per look | 13 ms | 2.3 ms (1.5 ms threaded) |
| Rollback per pass | 5 to 12 ticks | 2 to 3 ticks |
| Frames a second | 1 | 19 to 36 |
| Each real player told what they see move | 2 to 7 times a second | 12 to 14 times a second |

The flooder was let go, and both players dropped and brought straight back stood where they were held.

**Headroom is not met.** The target, reported beside the checks rather than as one, is a pass well inside a tick (under 16.7 ms) and almost none over a tick. A pass averages 27 to 29 ms, and about a quarter run over a tick. Netfox catches up, the tick rate holds, and players are told what they see twelve times a second or more. But a full instance has little to spare on four cores of this machine.

The rest of a pass is now sight:
- **The polygon:** 1.1 ms a look for about 120 walls in reach. Its walk is already the tightest GDScript has given it.
- **Netfox:** recording and restoring twenty synced properties a player a tick.

More headroom needs one of these, each a decision for the owner:
1. the visibility polygon in native code (a GDExtension);
2. more cores per instance;
3. fewer players an instance.

## Tests

| Suite | What it covers |
|---|---|
| `rpc_gate_test.gd` (5) | A burst passes and then the rate holds; each kind and each machine apart; room for speech and no more; a hundred refusals in five seconds is flooding; refusals spread thin are not |
| `sight_ledger_test.gd` (+1) | Skipping what is too far or unchanged never hides anything in sight, over a grid of things lasting and passing about two rooms and past them, and a light |
| `vision_field_test.gd` (+1) | Standing still keeps the polygon, and a wall changed makes it again, shown by a point lit from beyond the new wall and hidden by it |
| `instance_load.mjs` | Eighteen players: the tick rate held; a pass inside a tick on average; everybody else in to the end; each real player told ten times a second or more; the flooder let go; two dropped and back at once, standing where they were held and nowhere near where they came in; the pieces cut connections had sent bounded; no script errors |

**The instance smoke, play smoke and every suite** were run again after these changes.

Building them found the smoke's Kit and Jay could each go to a different gate on a floor with more than one, and never meet. A test hook now stands a player beside another by name (`warp:player:Kit`), and the probe invites by name (`invite:Kit`).

**Deliberate breaks:** five were made and each was caught:
- the allowance taken off using things, which let the flooder stay;
- taking over turned off, which refused a player back;
- the sight shortcut cutting short of what can be seen;
- a still viewer keeping their polygon through a wall changing;
- (from 11g) ENet's throttle left on.

## Consequences

- **A machine that floods is held, not killed.** Held, its player can be killed in the dark, as anyone held can. Coming back, it starts its allowances afresh.
- **A crashed game comes straight back.** Anybody holding a player's fresh ticket can take their place. A ticket is theirs alone, short-lived, and minted by the service for their session.
- **Server physics at 30 a second** puts creatures a step behind where they were at 60. None of the creature suites noticed.
- **Netfox's own inputs are not rationed** by the gate. Netfox keeps a bounded history and ignores what it does not expect, but a machine sending inputs as fast as it can costs the server a little for each. Rationing them would mean changing Netfox.
