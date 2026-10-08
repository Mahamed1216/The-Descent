# 0056: Parties and skulls

Date: 2026-10-07
Status: Accepted. Milestone 11e of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested** on this machine, end to end: the service, instance servers and scripted players, and the game itself, windowed.

## Context

The owner asked on 7 October 2026 for:
- parties formed by one player right-clicking another to invite them;
- party members' health bars at the top left;
- party members able to be betrayed;
- a red skull beside a player killer's name for three games, and a purple one beside a party betrayer's for ten.

The owner also chose parties of three, and a red skull for unprovoked kills only.

The plan's acceptance for 11e:
- invites by right-click and from the menu;
- health bars at the top left;
- betrayal counted;
- skull counts per game, shown wherever a name is.

Decision 0055 left every death recorded with its killer, and room in the record for whether it was unprovoked or a betrayal.

## Decision

### Parties in the menu

A player invites another by name from the PARTY panel, and the other accepts or declines there. The service keeps parties (`parties`, `party_members`, `party_invites`):
- up to three members, and one party an account;
- an invitation stands five minutes;
- accepting leaves any other party;
- a party of two that one leaves ends;
- if the leader leaves a larger party, whoever has been in it longest leads it.

The menu asks again every three seconds while the panel is open (`GET /v1/party`). Parties change rarely, and polling needs nothing the service does not already have, so the plan's `@fastify/websocket` is not added.

**A party goes down together.** Its key is the party's id, so matchmaking seats every member in the same instance. Once one member is in, the rest follow, even after the window has shut, as the instance's roster already allowed. On the instance server, members come in at the same entrance, a few paces apart.

### Parties in the dark

Two players who meet can make a party there ([`InstanceParties`](../../game/src/domain/net/instance_parties.gd)):
- **Inviting.** Right-click a player you can see, and choose *Invite*. The server sends the invitation only if the inviter is shown that player now and stands within speaking range, twelve tiles.
- **Answering.** The invited player sees who asks, with their skulls, and has thirty seconds to join or decline, by a click or by Y and N. Accepting leaves their party for the inviter's.
- **Leaving** is possible at any time, and the player is then a party of their own.

These parties belong to the instance alone.

**What members share** is a row each at the top left: name, skulls and health, and whether they are in, held or down. Never where they are. Each keeps their own loot, and friendly fire stays on.

### Skulls

When one player kills another, the instance server judges the killing ([`KillJudge`](../../game/src/domain/net/kill_judge.gd)), from every blow between players and every leaving of a party:
- **Unprovoked:** the victim had not struck the killer in the last minute, and carried no skull. Killing in self-defence, or killing a skulled player, earns nothing.
- **Betrayal:** the victim was in the killer's own party, or in a party the killer had left in the last minute, so leaving first does not dodge it.

The settlement reports both flags, and the service keeps the skulls (`accounts.red_skull_games`, `purple_skull_games`):
- an unprovoked kill sets red to three;
- a betrayal sets purple to ten;
- a new skull sets its count again rather than adding to it;
- red and purple are counted apart.

A run that ends after five minutes or more in the dungeon is a game, and counts both down by one. The game that earned a skull does not count, so a skull lasts the killer's next games, as asked. A player's machine never decides a skull.

**Where skulls show:**
- the name over a player in sight, only while they are in sight, so a name is never written over darkness;
- the party's health bars;
- invitations, in the dark and in the menu;
- the menu's party;
- the vault page's header.

11f puts them on chat lines.

The instance server marks a killer at once, from the judgement, so others see the skull before the service has written it.

## Tests

| Suite | What it covers |
|---|---|
| `parties.test.ts` (9) | An invitation by name, seen with the inviter's name and skulls, and accepted; refusing nobody, yourself, twice and a fourth; declining, and an invitation lapsing; a party of two ending and the lead passing on; accepting another party leaving the first; a party seated together under its key, even once the window has shut; an unprovoked killer marked red and a betrayer purple; counting down only by games of five minutes or more, never by the one that earned it; skulls told to the instance server |
| `kill_judge_test.gd` (5) | Unprovoked only without a blow from the victim in the last minute; a skulled victim earns nothing; only the victim's blows provoke; killing your own party is betrayal; leaving first does not dodge it for a minute |
| `instance_parties_test.gd` (5) | Everybody with their party or alone; an invitation accepted in time makes a party; late or answered by another, it is gone; three at most and nobody asked twice at once; leaving makes a party of your own, even of a party begun for you |
| `wallet.test.ts` (+0) | The account now carries its skulls |

**The instance smoke** adds:
- Elm and Fir came in as one party, so Fir's death is counted a betrayal;
- Kit is invited by Jay and told who asks, accepts, and each is shown the other on the party bars;
- Lark, of neither party, kills one of them, and the killing is counted unprovoked;
- the other, looking on, sees Lark carrying a red skull, and sees their friend down on the bars.

**The play smoke** adds two players who make a party in the menu, then press PLAY apart: they land in one instance, 72 pixels apart at one entrance.

**The game, windowed,** was pictured receiving an invitation, and with the party's bar after accepting it.

**Deliberate breaks:** four were made and each was caught:
- a skull counting down in the game that earned it;
- a party not seated together;
- killing a skulled player counted unprovoked;
- leaving a party begun for you keeping you in it.

## Consequences

- **Fighting rival parties stays the game.** Skulls mark only the unprovoked and the treacherous, as the owner chose.
- **A betrayal is counted however it is done.** A player who leaves a party and kills a former friend within the minute carries the purple skull all the same.
- **Parties in the dark last as long as the instance.** A party meant to last is made in the menu.
- **Placeholders for the owner:** five minutes for a game to count, and five minutes for a menu invitation.
