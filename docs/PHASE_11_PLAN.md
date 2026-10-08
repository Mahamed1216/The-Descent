# Phase 11 plan: multiplayer, parties and proximity chat

Date: 7 October 2026
Status: Accepted as the plan. The owner took all four decisions at the end on 7 October 2026, each as recommended.

**Progress:**
- 11a, usernames, is built ([decision 0052](decisions/0052-usernames.md)).
- 11b, the instance server, is built ([decision 0053](decisions/0053-the-instance-server.md)). Two choices made in building it:
  - the floor reaches a client a tile at a time, as its player sees it, never as a seed or a plan;
  - a player's own glow shows nobody else anything, so darkness can hide a player.
- 11c, matchmaking and instances, is built ([decision 0054](decisions/0054-matchmaking-and-instances.md)): rolling instances, six entrances, a 90 second hold for a dropped player, and the PARTY panel's way in. Parties are of one until 11e brings invitations.
- 11d, combat, creatures and settlement on the server, is built ([decision 0055](decisions/0055-combat-creatures-and-settlement-on-the-server.md)):
  - the instance server runs creatures, combat, traps, loot and the stairs;
  - the service rolls every source from a secret of the instance's own, and settles every run as the instance server reports it;
  - deaths leave remains anybody may search, and every death is recorded with its cause;
  - the client-driven online path is retired, which closes T5 and T5a.

  Four questions are flagged for the owner in the decision: whether a dead player's gold drops, looting between one player's own accounts, held players being killable, and insurance paying at the instance's end.
- 11e, parties and skulls, is built ([decision 0056](decisions/0056-parties-and-skulls.md)):
  - parties of three, invited by name in the menu or by right-click in the dark, and seated together;
  - health bars at the top left;
  - unprovoked kills and betrayals judged by the instance server;
  - skulls kept by the service, counted per game of five minutes, and shown wherever a name is.
- 11f, proximity text chat, is built ([decision 0057](decisions/0057-talking-in-the-dark.md)):
  - a line carries twelve tiles, through a wall only four;
  - it shows over the head of a speaker the listener sees, for five seconds, and reaches those who only hear as words alone;
  - `/p ` speaks to the party anywhere;
  - slurs are filtered on the server, and milder words by choice;
  - mute for the instance, block for good, and reports kept thirty days.

  Four questions are flagged for the owner in the decision: anonymous unseen speakers, reports keeping lines as said, the strong filter on by default, and who reads reports.
- 11g, proximity voice, is built ([decision 0058](decisions/0058-voices-in-the-dark.md)):
  - push to talk on V, through TwoVoIP 6.5 (Opus with RNNoise), relayed by the instance server and never kept;
  - twelve tiles, or four muffled through a wall;
  - a seen speaker named and placed, and an unseen one from nowhere;
  - sixty frames a second, and only well-formed frames;
  - chat's mutes and blocks.

  ENet's throttle on unreliable packets is now off, since it dropped most of a voice, and Netfox's inputs, while a floor was first shown. Three questions for the owner are in the decision.
- 11h, hardening, is built ([decision 0059](decisions/0059-hardening-the-instance.md)):
  - requests rationed per kind, and a flooding machine let go and its player held;
  - a fresh ticket takes over from a dead connection;
  - impossible speeds already refused by the server's own steps.

  Eighteen players hold at thirty ticks a second on four cores of this machine, each real player told what they see twelve times a second or more. Sight was cut to a sixth: shortcuts proven against the long way, looks on every core and spread over the ticks, creatures using only the walls near them, and server physics at thirty. Headroom is thin, a pass at 27 to 29 ms of a 33 ms tick; the options are in the decision for the owner.

**Phase 11 is built.** Every milestone from 11a to 11h is in place, tested on this machine and committed (11d to 11h together in 53f8f0a). What remains open, for the owner: the questions flagged in decisions 0055 to 0059, and 10b, the testnet deployment, which waits on the owner's wallet.

## What Phase 11 is for

**From the roadmap:** server-authoritative movement, combat, party state, instancing, reconnect handling and abuse protections.

**From the bible:**
- **The target:** six parties of three, eighteen players, in one instance.
- **Proximity voice:** "can create negotiation, deception, cooperation, and betrayal".
- **Meetings:** meeting another party must read as an event, not as the default.
- **Entrances:** floors need several entrances, far apart on the room graph.

**Asked by the owner on 7 October 2026:**
- proximity chat by voice and by text, with a text message shown above the speaker's head for five seconds;
- two players who meet can form a party, one right-clicking the other to invite them;
- party members see each other's health bars at the top left of the screen;
- party members can be betrayed;
- a player killer carries a red skull beside their name for three games, and a party betrayer a purple skull for ten;
- a username, chosen after signing in with a wallet;
- matchmaking that works while there are few players.

**Closed by it:** threats T5 and T5a. The client stops simulating its own run, so it can no longer lie about the journey or declare a richer floor.

**Not in Phase 11:**
- regions;
- skill-based or ranked matchmaking;
- bots;
- friends lists and guilds beyond parties;
- recorded voice;
- consoles and phones.

## What exists to build on

- **The game's rules are already apart from its drawing:** darkness, line of sight, doors, combat, items and floors are domain classes. A headless build of the game can run them as a server.
- **The service** (`services/game-api`) owns identity, sessions, wallet sign-in, runs, loot, the stash and the ledger. It also keeps the related-account marks of decision 0044.
- **Floors** already grew to 48 rooms for six parties (decision 0011), but they still have a single entrance.
- **The menu** already has a PARTY panel: four places, and a note that inviting waits for multiplayer.
- **The game's sound** (decision 0033) already models noise, which hearing range and occlusion can follow.

## Three conflicts to settle first

CLAUDE.md asks for conflicts to be explained before any code changes. These three need the owner:

1. **Party size.** The bible says parties of three (six of three make eighteen). The PARTY panel shows four places. Decision 4 below.
2. **Text above heads, and the darkness rule.** "Darkness must conceal information" is nonnegotiable. A message, a name or a skull drawn over a player standing in the dark would show where they are. **The proposed answer:**
   - anything drawn over a player shows only when that player is visible to you;
   - a line spoken by someone you can hear but not see goes to your chat log, marked unseen, with no position;
   - voice stays positional, because the bible wants sound to reveal activity.
3. **A red skull for every player kill.** Fighting rival parties is the game, so a skull for every kill would soon sit beside nearly every name and mean nothing. Decision 2 below recommends unprovoked kills only.

## The design

### Instances, and the server that runs them

**An instance** holds up to six parties sharing one stack of floors, grown from one seed. Each party goes down on its own. A floor is simulated while anyone is on it.

**An instance server** is the game itself, built headless, running one instance:
- movement, doors, light and line of sight;
- combat, monsters and containers;
- extraction.

Players send their inputs, and the server decides what happens.

**Darkness stays honest.** The server sends each player only what that player can see and hear. A modified client then has nothing hidden to reveal. This is tested: a client in an unlit room receives no creature, player, item or message it cannot see.

**Netfox** predicts a player's own movement on their machine and reconciles it with the server's answer, so moving does not feel delayed.

**Settlement moves to the server.** The instance server, with a credential of its own, tells the service what each player found, carried out or lost. The client no longer declares anything, which closes T5 and T5a.

**Joining an instance.** The service hands the game a short-lived signed ticket naming the account, the party, the instance and an expiry. The instance server checks the ticket. It never sees the player's session.

**A dropped connection.** The character stays where it stood, unable to act, for 90 seconds. Reconnecting in time picks it up again; after that it is settled as abandoned, which is a death, as the bible already rules. Nothing pauses.

**Transport.** ENet over UDP, with voice on a channel that may drop a frame rather than delay one.

### Matchmaking

**The recommendation: rolling instances.**
1. **PLAY** puts the player, or their whole party, in the pool for the entry floor.
2. **If an instance is open,** they join it. An instance is open while it holds fewer than six parties and is within its first four minutes. They come in at the free entrance farthest from the parties already inside.
3. **If none is open,** a new instance starts at once with them in it. Nobody ever waits for anybody.
4. **Players who press PLAY within a few seconds of each other** land in the same new instance.
5. **After its window,** an instance takes nobody new. It runs until its last player extracts, dies or abandons.

**Why not a countdown once two players are queued:**
- With few players, the first player waits, perhaps for a long time, before anything starts. Queues are what empty a new game.
- A countdown lobby that collects whoever turns up feels empty.

**Why not joining at any time until the instance ends:**
- Late arrivals land on floors already looted, next to players who are geared and in position.
- No entrance stays safe once the floor is busy.
- The bible's tension, not knowing whether anyone else is down there, turns into a stream of strangers.

**What players see.** "Entering the Catacombs" at once. Never a count of who else is inside: that uncertainty is the point.

**While players are few,** many instances will hold one party. That is the PvE game as it plays today. The 48-room floor already makes meetings rare, as the bible intends. As players grow, instances fill to eighteen within their windows by themselves.

**Pools.** One pool per entry biome at first. They are split by depth or region only once queues are full enough to bear it.

**Six entrances.** The generator chooses six entrances far apart on the room graph, as the bible asks. That is part of milestone 11c.

### Usernames

This can be built first, on its own.
- **When it is asked for:** after a wallet signs in, the game asks for a username if the account has none. Local device accounts are asked too: the wallet panel offers them a name, and 11c asks before queueing any account without one.
- **The rules:**
  - 3 to 16 letters, digits or underscores, starting with a letter;
  - unique, ignoring case;
  - reserved words (admin, moderator, Robinhood, the game's own name) and offensive words are refused;
  - so is anything that looks like a wallet address, so nobody can pose as one.
- **Where it shows:** on nameplates, the party health bars, invites, chat and the menus.
- **Changes:** one free change, then one every 30 days. These are placeholders; a token fee instead would be a sink, and the owner's call.
- **The service:** `accounts.username`, with a unique index ignoring case, and a history of changes. `POST /v1/account/username` sets it, and `GET /v1/account` includes it.

### Parties

- **Size:** up to three, pending decision 4.
- **Forming one in the dungeon:**
  - right-click a player you can see, within speaking range, and choose "Invite to party";
  - they see your name and any skulls, and accept or decline within 30 seconds.
- **Forming one in the menu:** PARTY invites by username before a run, and the party queues together.
- **What members share:**
  - each other's health bars at the top left: name, skulls and health, but never position;
  - a party channel for text, and for voice if voice is chosen.

  Each member keeps their own loot.
- **Leaving:** at any time. The party ends when one member is left.
- **Friendly fire is always on.** Betrayal is part of the game.

### Skulls

**Red, for a player killer:** shown for the killer's next three games. **Recommended:** only for an unprovoked kill, meaning the victim had not hit the killer in the last 60 seconds and carried no skull. Killing in self-defence, or killing a skulled player, earns nothing.

**Purple, for a party betrayer:** shown for the next ten games. It is earned by killing a member of your own party, or one you left in the last 60 seconds, so leaving first does not dodge it.

**Rules for both:**
- **What counts as a game:** a run that ends (by extraction, death or abandon) after at least five minutes in the dungeon. A skull cannot be shed by going in and straight out again.
- **A new skull resets its count** rather than adding to it.
- **Counted apart:** red and purple can show together.
- **Where they show:** beside the name, on a nameplate when the player is visible, on the party health bars, on invites and on chat lines.
- **Who keeps them:** the service, from kills the instance server reports. A client never decides a skull.

### Proximity text chat

- **Sending:** Enter opens the line. A message holds up to 120 characters, at most one a second.
- **Range:** heard within speaking range, about twelve tiles, shortened by walls and closed doors, as sound is.
- **Above the speaker's head for five seconds,** for players who can see the speaker. Players who hear but cannot see get the line in their chat log, marked unseen, with no position.
- **A party channel** (`/p`) reaches the party anywhere in the instance.
- **Mute and block:** a blocked player is never heard or read again.
- **Report:** keeps the reported lines for a person to review.
- **Filters:** slurs are filtered on the server, with a stronger filter in settings.

### Proximity voice

**The recommendation: voice through our own instance servers.**
- **How it travels:** TwoVoIP, a Godot 4 extension using Opus with RNNoise noise suppression, cuts the microphone into frames of about 1 KB a second. The instance server relays each frame only to players within hearing range, so nobody can listen from across the floor.
- **How it sounds:** played from the speaker's position, quieter with distance and muffled by closed doors.
- **Controls:**
  - push-to-talk (V) by default;
  - an open microphone with voice detection as an option;
  - mute, block and volume;
  - voice off entirely, in settings.
- **Nothing is recorded,** so reports cover text only.

**The alternatives:**
- **A hosted voice service** (Vivox, Agora, LiveKit Cloud):
  - less to build;
  - a monthly cost;
  - a third party carries players' voices;
  - none has an official Godot SDK.
- **Text first, voice later.**

### Abuse, privacy and compliance

Strangers talking to each other brings duties that are the owner's, and they need a legal look before any public testnet:
- an age rating that says users interact;
- terms and a code of conduct;
- reporting, muting and blocking from the first day.

Voice is personal data, so it is not recorded. Chat reports are kept 30 days, then deleted.

## Milestones

| | Milestone | Needs | Acceptance |
|---|---|---|---|
| 11a | Usernames | nothing new | A username is chosen after wallet sign-in. Refused: taken (ignoring case), reserved, offensive, address-like. Shown in the menus; changes limited |
| 11b | The instance server | Netfox | Two clients on one floor, with server-decided movement and doors and no felt delay. Each client receives only what it can see; a modified client finds nothing hidden |
| 11c | Matchmaking and instances | nothing new | Rolling instances as decided. Six entrances far apart. Parties queue together. An account without a name is asked for one before it queues. A dropped player reconnects within 90 seconds |
| 11d | Combat, monsters and settlement on the server | nothing new | The server decides PvE and PvP and settles extraction, death and loot. T5 and T5a closed. Every kill attributed |
| 11e | Parties and skulls | nothing new | Invites by right-click and from the menu. Health bars at the top left. Betrayal counted. Skull counts per game, shown wherever a name is |
| 11f | Proximity text chat | nothing new | Above the head for five seconds to those who can see, the log for those who only hear. Party channel; mute, block and report; limits and filter |
| 11g | Proximity voice | TwoVoIP, or the chosen service | Relayed by range, push-to-talk, muffled by doors, mute and block, nothing recorded |
| 11h | Hardening | load tooling | Eighteen players an instance under load. Reconnects, floods and impossible speeds handled. Threat model updated |

Each milestone ends as before: what works, the files, how it was verified, its limits and the next step. The game keeps playing offline throughout.

## Tests

- **Per milestone:** GdUnit for the game, vitest for the service, and a new suite that runs a headless instance server against scripted clients.
- **Darkness:** a client in an unlit room receives no creature, player, item or chat bubble it cannot see.
- **Matchmaking:** simulated arrivals at one, two, five and twenty players a minute. Nobody waits, and instances fill as they should.
- **Skulls:**
  - an unprovoked kill;
  - self-defence;
  - killing a skulled player;
  - killing a party member, and one who has just left the party;
  - which games count.
- **Chat:** limits, the filter, mute and block, and how long reports are kept.
- **Load:** eighteen players an instance, and as many instances as a host can carry.

## Dependencies, and why

Each one is explained again when it is added, as CLAUDE.md asks:
- **Netfox** (MIT): prediction and reconciliation for server-decided movement and combat. Writing our own would take months.
- **TwoVoIP** (an Opus and RNNoise extension), if voice goes through our servers: Godot can capture a microphone but has no voice codec.
- **`@fastify/websocket`** in the service, for the realtime channel matchmaking and parties use.

**Matchmaking, parties and chat outside the dungeon:** recommended in the service itself, with one identity and one database. Rolling instances are simple to run. Nakama, an open-source game backend, is the alternative if social features grow into friends, groups and leaderboards.

## Risks

- **Netcode is the largest single piece of work in the project.** Expect it to take the longest of these milestones.
- **Hosting cost:** one instance server per instance, scaling with concurrent instances. While players are few, many instances are one party each: cheap, but each is a process.
- **Cheating moves to the network:** speed and floods. The server decides everything, so the worst a cheat can do is lag itself.
- **Voice moderation is hard.** Push-to-talk by default, with mute, block and report from the first day.
- **The single-player game must keep working offline,** as it does now.

## Decisions for the owner

**Decided on 7 October 2026.** The owner chose the recommendation in all four:
- **Matchmaking:** rolling instances.
- **The red skull:** unprovoked kills only.
- **Voice:** through our own instance servers.
- **Party size:** three.

The options as they were put:

1. **Matchmaking.**
   - **Recommended:** rolling instances. A new instance starts at once, and others join it during its first four minutes, up to six parties, at entrances far apart. Nobody ever waits.
   - **Alternatives:**
     - a countdown once two players are queued, then the game starts with whoever is there; a lone player waits;
     - joining running instances at any time until they end.
2. **The red skull.**
   - **Recommended:** unprovoked kills only. The victim had not hit the killer in the last 60 seconds and carried no skull.
   - **Alternative:** every player kill.
3. **Voice.**
   - **Recommended:** through our own instance servers, with Opus by TwoVoIP. The server enforces range; push-to-talk by default; nothing recorded.
   - **Alternatives:**
     - a hosted voice service;
     - text in Phase 11, voice after it.
4. **Party size.**
   - **Recommended:** three, as the bible says: six parties of three in an instance.
   - **Alternative:** four, as the menu shows.

**Placeholders the owner may change:**
- usernames: one free change, then one every 30 days, or a token fee instead;
- a game counts for skulls after five minutes in the dungeon;
- 90 seconds to reconnect;
- chat reports kept 30 days.

**Before any public test:** a legal and privacy review of chat and voice between strangers.
