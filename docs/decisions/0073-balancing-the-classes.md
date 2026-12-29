# 0073: Balancing the classes

Date: 2026-11-04
Status: Accepted. On 2026-11-04 the owner kept all four changed numbers and took the three other
recommendations below. Milestone 13e of the
[Phase 13 plan](../PHASE_13_PLAN.md), its last.

## Context

The plan asks 13e to run the economy and combat simulations with classes, check that no class is
dominant in the duel tests, and put the numbers to the owner before any is approved. The economy
simulation (decision 0041) knew nothing of classes. Nothing in the game could fight two delvers
against each other outside a live instance.

## Decision

### A duel table, on the game's own rules

- [Duelist] is one side: a class in its kit as [ClassKit] makes it (worn, quality 0.35, condition
  0.8), its numbers from [ClassEffects], and what its gear does from [LoadoutEffects]. It takes a
  blow as [Combatant] does: the guard through [DefenceResolver] and [GuardState], then its back,
  its ward ([Barrier]) and its armour ([HealthPool] with [Resistances]), the burn and the stagger
  ([StaggerMeter]). Its stamina and mana are [StaminaPool] and [ManaPool]. Every one of these is
  the game's own class, not a copy of it.
- [Duel] runs two of them in a lit room, 18 tiles by 12, at the instance server's 30 ticks a second.
  A swing lands once its wind-up is done, through [HitResolver] and the eight-way facing the server
  keeps. A bolt flies until it strikes, its reach runs out or the stone stops it, judged from where
  it was loosed. A spell lands as its cast ends. A healing draught heals at once, as it does. A duel
  still undecided after 120 seconds is a draw.
- [DuelTactics] chooses what each side does, by what it holds rather than its class's name:
  - a shield fights behind it;
  - a bow keeps its distance, draws to the full, and snaps a shot when pressed;
  - a focus casts a ward and bolts, drinks a mana draught, and keeps its distance;
  - anything else closes in.

  Each side sees the other's place only as it was a reaction ago (0.16 to 0.32 s, by skill), and
  an act the other began only once a reaction has passed. It strikes at openings: a body rocked,
  out of breath, drawing, casting, or recovering from a swing. It answers a blow it sees coming
  with a parry (by skill) or a dodge, and it leads a moving target as well as its skill allows.
  Both sides are drawn at the same skill, each a little better or worse on the day.
- [DuelTable] fights every pairing from both ends of the room. A class winning more than 55% of
  its duels against **every** other class is dominant, a draw counting half. A pairing one side wins
  more than 70% of is lopsided: allowed, as one class answering another is, but put to the owner.
- `tools/duel_report.gd` writes the table. `duel_test.gd` holds the plan's test: no class dominant
  at 12 duels a pairing, seed 1.

### What the duels found, at the numbers as they were

100 duels a pairing, seed 1. A row's share of wins against each column, a draw counting half:

| wins against | Knight | Ranger | Mystic | Assassin | overall |
|---|---|---|---|---|---|
| **Knight** | 50% | 61% | 100% | 100% | 87% |
| **Ranger** | 40% | 50% | 98% | 100% | 79% |
| **Mystic** | 0% | 2% | 53% | 44% | 15% |
| **Assassin** | 0% | 0% | 56% | 52% | 19% |

- **The Knight beat every class.** Behind the grave shield, 90% of a blow stops for little breath
  over 170 degrees, and its plate halves what gets through. Its guarded strikes landed 45% of a
  full blow with the shield still up. The Knight barely lost health in any duel: in a trial run at
  60 health instead of 160, it won just as often.
- **A snap shot loosed point blank outfought a dagger.** It took 0.05 s to loose and 4 breath,
  could not be parried, and did as much damage a second as a sword. A cornered Ranger simply
  fired.
- **The Mystic lost to everyone.** Spark did 9 damage.

### Four numbers changed

| Number | Was | Now | Why |
|---|---|---|---|
| Grave shield, share of a blow struck from behind it | 0.45 | **0.25** | the only change that stopped the Knight beating everyone |
| Grave shield, breath per point blocked | 0.45 | **0.8** | blocking is still cheaper than with a blade (0.85), as a content test holds it must be |
| Snap shot, wind-up and breath | 0.05 s, 4 | **0.12 s, 8** | point blank, no better than a dagger |
| Spark, damage | 9 | **12** | the Mystic stands a chance |

Each was tried on its own and together with the rest before it was kept. These made no
difference, and were not changed:
- the Knight's health, at 130, 140 or even 60;
- the shield's arc;
- the shield stopping 80% rather than 90%.

A dagger striking from behind at 1.75 times, with its quick blow at 11, moved the Assassin only
from 29% to 33% overall. A guarded strike at 0.2 left the Knight unable to finish anyone.

### What the duels find now

| wins against | Knight | Ranger | Mystic | Assassin | overall |
|---|---|---|---|---|---|
| **Knight** | 50% | 54% | 86% | 57% | 66% |
| **Ranger** | 46% | 50% | 44% | 89% | 60% |
| **Mystic** | 14% | 56% | 46% | 60% | 43% |
| **Assassin** | 43% | 11% | 40% | 52% | 31% |

- **No class is dominant.** The classes answer one another:
  - the Knight beats the Mystic, whose sparks it blocks;
  - the Mystic beats the Ranger and the Assassin;
  - the Ranger beats the Assassin, whom it shoots as it closes.
- **The Knight now mostly stands its ground.** 92% of its duels with a Ranger, 86% with an
  Assassin and every mirror run the full two minutes undecided. Behind a shield it is hard to kill
  and slow to kill with.
- **The Assassin is the weakest in a lit room** (31%). Its strengths are the dark and the first
  blow struck unseen, which a lit duel cannot show.

### The economy, with classes

The simulation (decision 0041) now makes every character of a class and gives it its kit, as the
service does:
- kit pieces are worn straight away, never sold or insured, and lost with the character;
- a death makes the next character, the same class again 70% of the time;
- Rangers buy arrows (25 gold a bundle of 20) and Mystics mana draughts (45 gold) when the stash
  runs short, and keep what they find of them.

Assumed until playtests measure them:
- shares of 30% Knight, 25% Ranger, 20% Mystic, 25% Assassin;
- 14 arrows loosed a floor, a third found again;
- 0.3 mana draughts drunk a floor;
- the floors as deadly to every class.

10,000 players over 180 days, beside the game without classes (`no_classes`) and with both supplies
at twice the price (`class_supplies_double`):

| | Without classes | With classes | Supplies at twice the price |
|---|---|---|---|
| Gold made a day played | 2,392 | 2,385 | 2,388 |
| Gold sunk a day played | 363 | 402 | 443 |
| Coin burnt | 46.39M | 46.39M | 46.35M |
| A Ranger's arrows a run | | 79 gold (6.5% of the 1,207 a run makes) | 158 gold (13%) |
| A Mystic's mana draughts a run | | 1.7 gold | 3.4 gold |

- **A kit adds no gold.** It is never sold, so gold made a day is a shade lower with classes, not
  higher.
- **Arrows are a real gold sink.** About a tenth more gold is spent with classes, nearly all of it
  Rangers buying arrows.
- **Mana draughts are barely bought.** The loot tables hold enough of them, at half the healing
  draught's weight, for a Mystic drinking 0.3 a floor.
- **Coin is untouched.** Classes change nothing that is paid in the token.

## Tests

- `duel_test.gd`:
  - each side is its class in its kit;
  - a raised shield takes most of an arrow, a blow from behind is not blocked, a parry rocks the
    striker, and a ward turns what it holds;
  - arrows and mana are counted, and a draught heals once;
  - a duel is the same for the same seed;
  - no class beats every other.
- `sim.test.ts`:
  - every run is some class's, and every death makes another character;
  - arrows are bought only by Rangers and mana draughts only by Mystics, at the shelf price;
  - the game without classes gives no kit and buys no class supplies;
  - gold and coin are still conserved.

## Not done here

- **The duel is a lit room.** The dark, doors, corridors, the floor's creatures and other players
  are not in it, and every one of them changes a real fight. The tactics are assumptions about how
  people play. Playtests' numbers should replace them before any number here is called settled.
- **Kit against kit only.** Found gear, organs, resonance abilities (the Knight's Bulwark works
  only offline) and the foci the Mystic finds later are not in the table. Found shields keep their
  own numbers: the crown tower shield still strikes at 0.45 from behind, the bucklers at 0.6.
- **The economy assumes how classes are played.** Each class's share, its death rate and its use of
  arrows and draughts are guesses until telemetry.

## Consequences

- The Phase 13 plan's last test holds: no class is dominant in the duel tests.
- Four numbers changed, each written in its resource with this decision's number. The owner kept
  all four, and settled the rest below as recommended.

## Decisions for the owner

1. **The four balance changes above.** Settled 2026-11-04: the owner kept all four, as
   recommended. Without them the Knight beats every class and the Mystic loses to every class.
2. **The Knight standing its ground.** Settled 2026-11-04: accepted, as recommended. Most Knight
   duels now end undecided. Accepted for now, as the class that "blocks passages and protects allies", and revisit after playtests.
   The alternative is weaker plate on the Knight's kit, which would also change every floor it
   fights.
3. **The Assassin in a lit room.** Settled 2026-11-04: accepted, as recommended. Its strength is
   the dark, which the next
   pass of this table should model with a first blow struck unseen. The alternatives are a harder
   dagger or a strike from behind worth more, which did little here.
4. **Arrows at 25 gold a bundle and mana draughts at 45** (from decisions 0070 and 0071). Settled
   2026-11-04: both kept, as recommended. Arrows cost a Ranger about 6.5% of what a run makes. At twice the price
   it would be 13%, a tax on one class. Mana draughts are barely bought at 45, because the floors
   supply them.
