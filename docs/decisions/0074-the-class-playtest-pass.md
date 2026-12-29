# 0074: The class playtest pass, and a film of the game online

Date: 2026-11-04
Status: Accepted. Begun after the Phase 13 plan was finished (decisions 0069 to 0073), at the
owner's word: "start the playtest pass with all the classes, then record a video from selecting
class, customizing, inviting players to playing the game".

## Context

Every class had been built and balanced on paper and in a lit-room duel table (decision 0073), but
no class had been played through the whole game online. That means:
- made in the camp and dressed;
- carrying its kit down through matchmaking into an instance;
- fighting the floor's creatures;
- coming home with what it carried.

The owner also asked for a film of that path, from choosing a class to playing with others.

## Decision

### Every class played online, end to end

`game/tools/class_playtest.mjs` runs the service with its local launcher against the local
database, as the play smoke does. For each class a player of its own:
- is made in a look and finds its kit in the stash;
- goes down carrying it and wears it from the pack;
- fights the two nearest creatures;
- drinks when hurt, and goes out through the gate.

The service is then asked what came home. It writes `playtest.json`, `playtest.md` and each
player's events.

The players are instance probes, played by [ScriptedFighter], a new fight step for the scripted
player. Like the duel table's tactics (decision 0073), it fights by what is held:
- a bow keeps its distance and draws to the full;
- a focus wards when something closes, casts sparks, and asks for a mana draught when it runs dry;
- a shield goes in behind it;
- anything else strikes twice and steps back.

The probe and the scripted player also learned:
- `wear[:torch]` (the kit put on from the pack);
- `aim:<kind>` and `spell:<n>`;
- `fight:<s>`;
- `await:<s>` with `--release-on=<word>|<word>`, ended by a line heard said.

The probe also now:
- dresses its own delver in what the server says it wears;
- is given its class's numbers, as the game's delver is;
- reports its mana and its arrows.

### What the playtest found, five runs

The two nearest creatures on the first floor, fought by the scripted tactics:

| Class | Came home | Creatures killed a run | Notes |
|---|---|---|---|
| Ranger | 5 of 5 | 2.4 on average | about 10 arrows loosed a run; every arrow counted home |
| Mystic | 5 of 5 | 2.2 | mana never below 20 of 100; the mana draught was never needed |
| Knight | 3 of 5 | 1.0 | drank in most runs; wears the shield, so no light of its own |
| Assassin | 1 of 5 | 1.0 | died in four runs of five |

That is the reverse of the duel table, where the Knight led and the ranged classes trailed. Creatures
can be kept at a distance and shot or burnt, and a player who is kited is harder to keep at bay. The
scripted tactics are crude: the numbers say which way a class leans, not how strong it is in a
player's hands.

### Bugs found and fixed

- **The first PLAY of a quiet instance failed in the game.** The service waits up to 30 seconds
  for a new instance to start listening; the game gave up after 10, said the vault did not answer,
  and left a seat the service had kept. PLAY now waits 45 seconds (`Online.PLAY_SECONDS`; `GameApi`
  requests take a time limit).
- **The pack screen online showed every class 22 kg of carrying room.** A Knight (26 kg) carrying
  its kit in the pack was shown over-burdened. The server and the game's own steps were right; only
  the screen was wrong. The online floor's equipment now takes the class's room.
- **Tools:** the game's `warp:` step sent only its first word (`warp:player:<name>` did nothing),
  and the play smoke made no character, which PLAY has needed since decision 0069. Both fixed.

### For the owner: what a new player meets

The first two were taken as recommended on 2026-12-29 and built in
[decision 0076](0076-the-kit-goes-on-at-the-door.md).

1. **A new character arrives unarmed.** The kit lands in the stash and goes down in the pack.
   Wearing it is the pack screen's job, "one keypress into the run" by design. Until then a Knight
   has no weapon, no guard and no armour, and carries its kit's weight. Recommended: a character's
   first run puts its kit on at the door.
2. **"Enter the dark together" goes down with nothing.** The party panel's way down carries
   nothing packed, so a party member gets the issued sword and torch and leaves the class's kit in
   the stash. Recommended: that button sends the player to the camp to pack, or carries what they
   last packed.
3. **The Knight chooses between its shield and its light.** Its kit's grave shield and pitch torch
   both take the off hand. A Knight behind its shield is in the dark unless someone else carries a
   light, which is party play working as meant, but alone it walks blind. Recommended: keep it, and
   say so in the camp's card ("Shield or torch: one hand"); or give the Knight a strap-on lantern
   later.
4. **The Assassin dies most on the floors as well.** It was weakest in the lit duels and the
   weakest here too. Its strength is meant to be the dark and the first unseen blow, which neither
   test shows. Recommended: a pass on the Assassin after real playtests: a backstab, or more health.
5. **A nameless account is told to choose a name, but not shown where.** The party panel opens the
   name prompt when PLAY refuses for want of one; the camp only writes a line. Recommended: the
   camp opens the same prompt.

### A film of the game online

The film is made in three steps:

- `game/tools/film/walkthrough.tscn` (`walkthrough.gd`) stands in for the player's hands in the
  real game, signed in to a real service. It answers the first-run questions and chooses a name off
  camera. Then it goes through the camp and down, on the real screens at a viewer's pace, under the
  trailer's own captions (`launch_overlay.gd`):
  - looks at every class and chooses the Knight;
  - dresses it in crimson and gilt and keeps the look by name;
  - makes it;
  - calls two friends into a party by typing their names;
  - packs the kit and goes down;
  - puts the kit on, walks with the friends, and fights beside them.

  It prints a mark for each part.
- `game/tools/film/record_walkthrough.mjs` runs the service and makes the two friends (a Ranger and
  a Mystic, each in a look of its own). They accept the invitations and go down once the party is
  made, so the instance is open when the player comes down. The script films the screen with ffmpeg
  (a game playing over a network runs in real time, which the movie maker cannot film).
  - The friends are instance probes. They wait at the entrance until the player says "Together"
    to the party, follow, and close in to fight when the player says "Stay close": real party chat,
    heard as any player hears it.
  - The test hooks stand the three beside a creature during a cut to black.
- `game/tools/film/compose_walkthrough.mjs` cuts it by the marks into three parts: the camp and the
  party, the arrival, and the fight. It lays the game's own CC0 music under them: Dark Intro into
  Dark Shrine Loop, the dungeon ambience, and the fight music.

The result is `trailer/the_descent_walkthrough.mp4`: 99 seconds at 1080p, 29 MB, with a 720p copy
in `art_review/`. It shows nothing the game does not do. The friends are scripted players, and the
cut to the fight hides a test hook's warp; both are said here.

**Traps:**
- **The service lets one address register five devices an hour.** The game itself registers from
  127.0.0.1, so a sixth take in an hour silently played offline. The recorder now registers the
  player's install itself from an address of its own, and hands the game that session in
  `test_saves/session.cfg`.
- **A warp stands the delver anew.** A scripted player holding the old one stood forever; the
  director follows the floor's delver.
- **A bag's placements are kept by id, not by their place in the list.** Equipping by list
  position put on the wrong things; `index_at(origin)` is the id.
- **The probes come in slowly.** The director waits in black at the entrance until it sees the
  friends.

## Tests

- `scripted_fighter_test.gd`:
  - a bow backs off from what is close and draws at what is far;
  - a focus wards, casts sparks, and asks for a mana draught once;
  - a shield guards and strikes;
  - a hurt fighter asks for a healing draught once;
  - nothing in sight holds nothing;
  - the scripted player's await, spell and fight steps.
- `class_playtest.mjs` passes for all four classes.

The play smoke (now with characters) passed in full once. Later runs failed its rejoin checks under
load, with the probe as it was committed as well as with the new one. Its chest check fails when the
chest rolls nothing, which it does most of the time since decision 0042.

## Consequences

- Every class is known to work online from the camp to the gate, kit and all.
- Two bugs a real player would have met are fixed.
- Five findings about a new player's first minutes are put to the owner.
- The film is ready to share. Posting it anywhere waits on the owner's word.
