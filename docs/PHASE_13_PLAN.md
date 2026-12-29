# Phase 13 plan: classes and characters

Date: 28 October 2026
Status: Accepted. The owner asked for classes on 28 October 2026 and settled four questions the
same day (below), and took every recommendation on the three that followed.

## What the owner asked for

A player chooses what kind of fighter to be before playing (an Archer, a Mage and the like). Each
class starts with its own basic weapons and its own starting stats. A player creates a character;
the character is given its class's kit once; if the character dies, the player creates another.
The way a character looks can be saved and applied again to the next one. Mages cast damaging
spells on mana, and there are mana potions like the health potions, a little more limited, with
cheaper and dearer spells, as games of this kind do.

## What the owner settled, 28 October 2026

1. **A class sets base stats as well as a kit.** Health, stamina, mana, speed and carrying room
   differ by class, and gear still adds to them.
2. **Four classes now:** Knight, Ranger, Mystic and Assassin, with the bows (12e) and the focus
   (12f) built in this phase.
3. **Damage spells are allowed**, paid for in mana, with mana draughts.
4. **A character is given its kit once** and keeps it until it dies; then a new character is made.
   Appearance can be saved and reapplied.

### What these change, and where it is written down

Each overturns something written, so each gets an ADR naming it as the owner's decision:
- **The pillar "a delver is what they wear"** (CLAUDE.md's "equipment defined roles", the bible's
  "no stats to put points into"). Gear still defines what a delver can *do*: a bow shoots and a
  focus casts. A class decides how much a body can take, carry and channel. There are still no
  levels and no points to spend; a class's numbers are fixed.
- **Phase 12's decision 4** (a focus of utility magic only, no damage).
- **Death.** Until now a delver who died lost what they carried and went on. Now the character
  dies too. The stash, gold, coin, red skulls and the account's name are the account's and stay.

## What other games do with mana, and what this takes from them

- **Dark and Darker** (the nearest extraction game): spells do not regenerate in a fight. They
  come back by resting, by a wizard's meditation, or at a campfire, and stronger spells come back
  more slowly. The lesson: in a game of attrition, magic must be a resource a run spends, not a
  tap that refills.
- **Elden Ring:** health flasks and mana (FP) flasks share one count, which the player divides.
  The lesson: a mana potion that competes with a health potion for the same room is a real choice.
- **Path of Exile 2:** mana flasks refill as the player kills. The lesson: fights can pay for
  their own spells.
- **Diablo IV:** mana regenerates and mana potions were left out, because drinking constantly
  felt bad. The lesson: cheap, spammable restores make every press meaningless.

**So, here:**
- mana regenerates slowly, and only after a few seconds without casting or being hit;
- meditating (kneeling still, in the dark, with a key held) regenerates it fast and leaves the
  caster open;
- mana draughts restore half the pool at once, against a healing draught's three quarters of health;
- mana draughts are never issued free and cost more. They take bag and belt room that a healing
  draught would.

## The design

### Accounts and characters

- **The account keeps:** the stash, gold, coin, red skulls, the name, and saved looks.
- **A character is:** a class, a look, and whether it lives. An account has one living character
  at a time.
- **PLAY without a living character** asks for one to be made: choose a class, choose or apply a
  saved look, confirm.
- **A character who dies in a run is dead.** The camp then opens on making the next one. The
  stash is untouched.
- **Online, the server owns it all.** The character, its class and its look are kept by the
  service. The instance server reads them when a delver joins and applies the class's numbers
  itself. The player's machine never says what its stats are.

### The four classes

Today every delver has health 130, stamina 100, speed 116 and carry room 22.

| | Health | Stamina | Mana | Speed | Carry | Kit |
|---|---|---|---|---|---|---|
| **Knight** | 160 | 90 | 20 | ×0.95 | 26 | iron sword, grave shield, worn knight helm and cuirass, pitch torch |
| **Assassin** | 110 | 120 | 30 | ×1.08 | 20 | bone dagger, worn assassin hood and jerkin, pitch torch, a skeleton key |
| **Ranger** | 120 | 110 | 30 | ×1.04 | 22 | hunting bow, thirty arrows, worn archer leathers, pitch torch |
| **Mystic** | 100 | 90 | 100 | ×1.00 | 20 | ash staff (a focus), a novice's robe (new), two mana draughts, pitch torch |

Kit pieces are the existing items (the knight, assassin and archer sets' pieces, the grave
shield, the skeleton key), given in worn condition. The numbers are placeholders until the
balance milestone. The healing draught every run is issued stays for every class.

### The kit is bound to the character

- The kit is put in the stash when the character is made, marked with that character.
- It can be worn and packed like anything else.
- It cannot be sold, traded, insured, bound or broken down at the crucible.
- When its character dies, whatever of its kit is still in the stash crumbles. Everything found
  stays.
- So the kit is given once (a better sword found on run two simply replaces it), dying gives a
  new character a fresh kit, and no kit can be farmed with throwaway characters.

### Bows (from 12e)

- **Drawing.** A bow is drawn by holding the attack and loosed by letting go. A full draw (0.8 s)
  flies further and hits harder. Holding a draw costs stamina.
- **Arrows are items** (Phase 12 decision 3): twenty to a cell, light. Each shot spends one, and
  about a third can be picked up where they fell.
- **Projectiles** online are simulated by the instance server, reusing the crossbowmen's `Bolt`.
  They stop at walls and shut doors.
- **Into the dark.** A shot loosed into the dark hits what is there. The shooter learns of it
  only by sight or by the hearing rule.

### Magic (12f, with damage)

- **A focus is a weapon** that carries spells; the ash staff carries three. Found foci carry
  others, so gear still decides which spells a delver has.
- **Any class can cast** from a focus in hand, as far as its mana goes. A Mystic simply has five
  times a Knight's.

| Spell | Tier | Mana | Cast | What it does |
|---|---|---|---|---|
| Spark | 1 | 8 | 0.3 s | a quick, short, weak bolt |
| Wisp Light | 1 | 12 | 0.5 s | a light thrown ahead that burns 30 s: a light source by the darkness rule |
| Ember Bolt | 2 | 22 | 0.7 s | a slower bolt that hits hard and sets burning |
| Ward | 2 | 20 | 0.4 s | the next blow within 10 s is turned, up to 30 |
| Frost Nova | 3 | 40 | 0.9 s | a burst about the caster that slows everything near; 12 s before it is ready again |

- **Casting** slows the caster. A stagger breaks a cast and half its mana is lost.
- **Mana** returns at 2 a second after 4 s without casting or being hit, and at 10 a second while
  meditating.
- **The mana draught** restores half the pool. It is sold dearer than a healing draught, found
  half as often, and never issued.
- **The darkness rule holds.** A spell's light is a light like a torch's. No spell shows what the
  dark hides: a bolt into the dark tells the caster only what they see or hear.

### Looks

- **A body for each class:** a generated model for the Knight, the Mystic and the Assassin,
  rigged with the delver's clips. The delver is already a ranger in leather.
- **Colours** for cloth, leather and metal, taken from a mask made of each body's own texture,
  and a skin tone.
- **Looks are saved by name**, up to five per account, and applied in one click when the next
  character is made.
- **Online,** other players see a delver's class body and colours. The server keeps them as
  choices from fixed lists, never as free values.

## The milestones

| | Milestone | Acceptance |
|---|---|---|
| 13a | Characters and the melee classes | Making a character (Knight or Assassin), its kit bound and given once, class numbers applied offline and on the instance server, death ending the character, the stash kept. Save format and service migrated; old accounts asked for a character at their next PLAY |
| 13b | The Ranger | Bows, arrows as items, draw and loose, projectiles decided by the server, the darkness rule on shots |
| 13c | The Mystic | Mana, a focus and its spells, meditation, mana draughts, all decided by the server |
| 13d | Looks | Class bodies, colours, saved looks, seen by others online |
| 13e | Balance | The economy and combat simulation with classes, the numbers put to the owner; the ADRs |

Each stands alone and leaves the game playable. Until 13b and 13c land, the Ranger and the Mystic
are shown in the class list, marked as coming.

**Progress.** 13a is built (decision [0069](decisions/0069-characters-and-classes.md)). 13b is
built (decision [0070](decisions/0070-the-ranger-s-bow.md)): the Ranger is playable. 13c is built
(decision [0071](decisions/0071-the-mystic-s-focus.md)): the Mystic is playable, so every class is.
13d is built (decision [0072](decisions/0072-class-bodies-and-looks.md)): each class is drawn as its
own body, dressed in the camp before it is made, with looks kept by name and others seen online in
their class and colours; bows are drawn and spells cast with clips of their own.
13e is built (decision [0073](decisions/0073-balancing-the-classes.md)): a duel table on the game's
own combat rules and the economy simulation with classes. At the old numbers the Knight beat every
class, so four numbers changed and no class is now dominant. The owner kept all four changes and
accepted the Knight's stalemates, the Assassin in a lit room, and the arrows' and mana draughts'
prices as they are.
**Phase 13 is complete.** The playtest pass that followed (decision
[0074](decisions/0074-the-class-playtest-pass.md)) played every class online from the camp to the
gate, fixed two bugs, put five findings about a new player's first minutes to the owner, and made a
film of the game online.

## Tests

| Milestone | Tests |
|---|---|
| 13a | Each class's numbers on the player and the net delver. The kit is given once, bound, refused at sale, trade and insurance, and crumbles on death. Death ends the character and keeps the stash. PLAY is refused without a living character. Save migration from v6. The service's migration, routes and refusals |
| 13b | Draw, loose and stamina. An arrow spent, and some picked up. Projectiles stop at walls and doors, and are decided by the server. A shot into the dark reveals nothing unseen |
| 13c | Mana spent by tier; regeneration and its delay; meditation broken by a hit. A cast broken by a stagger. Mana draughts. Wisp Light lights as a torch does and no further. Server authority |
| 13d | A saved look applied to a new character. Only listed choices accepted by the server |
| 13e | The simulation with classes; no class dominant in the duel tests |

## Credits and dependencies

- **Higgsfield, 127 credits left.**
  - Three class bodies (Tripo 18 and Meshy 8 each): 78.
  - Bow-draw and casting clips (Meshy, 8 each): about 24.
  - About 100 in all.
- **No new code dependencies.**

## Risks

- **Identity.** Class numbers move the game towards stat-driven play. They are kept fixed,
  modest and few, and gear still decides what a delver can do.
- **Balance in PvP.** Ranged damage and burst spells change duels. 13e runs the duel and economy
  simulations before any number is approved.
- **Darkness.** Arrows, bolts and lights each get a test that they tell nothing the dark hides.
- **Economy.** Free kits for every new character must never be sellable: they are bound, and that
  has tests.
- **Scope.** This is three of Phase 12's milestones and a new system. It is ordered so each step
  stands alone.

## Decisions for the owner

**Settled.** The owner took every recommendation:
1. an installed organ passes to the next character;
2. a generated body per class, with colours and saved looks;
3. every class has some mana.

What was put to the owner:

1. **An installed organ when its character dies.**
   - **Recommended:** it stays with the account and passes to the next character. Organ surgery is
     a coin sink; losing an organ at every death would end it, and today a death does not take
     one.
   - **Alternative:** it dies with the body.
2. **Looks.**
   - **Recommended:** a generated body per class, with colours and saved looks (about 100 of the
     127 credits).
   - **Alternatives:**
     - colours and saved looks on the one delver body: no credits;
     - two bodies per class, which needs more credits.
3. **Mana for every class.**
   - **Recommended:** every class has some, so a Knight can light a room from a found focus.
   - **Alternative:** only the Mystic casts.
