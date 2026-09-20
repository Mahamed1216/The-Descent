# The Descent: Condensed Game Design Bible

## High concept

The Descent is a top down pixel art dark fantasy extraction RPG. Players enter a shifting underground world alone or in small parties. They explore, fight monsters and rival groups, collect equipment and biological relics, descend for better loot, and extract before death takes everything they carried.

The memorable part of the game is not simply finding higher damage. Rare items change how players interact with darkness, movement, rooms, enemies, and risk.

## Player experience pillars

1. Darkness makes information valuable.
2. Every floor creates a leave or descend decision.
3. Combat rewards aim, positioning, timing, stamina, and environment use.
4. Equipment changes behavior and role rather than only increasing numbers.
5. Rare organs create dramatic rule changes.
6. Extraction turns valuable loot into tension.
7. Items accumulate history and economic identity.

## Camera and presentation

Use a top down perspective similar in readability to classic creature collecting RPGs, but with dense modern dark fantasy pixel art. The camera follows the player without revealing undiscovered rooms. Walls, doors, elevation, fog, lighting, and line of sight must preserve uncertainty.

## Core run loop

1. Prepare equipment, consumables, one protected item, and party composition.
2. Enter the current dungeon instance.
3. Explore rooms while managing light, sound, health, stamina, weight, and durability.
4. Fight monsters, solve environmental problems, detect secrets, and loot.
5. Decide whether to extract or descend.
6. Extract successfully to secure carried items and currency rewards.
7. Repair, trade, craft, perform organ surgery, and prepare again.

## Darkness and information

No perfect minimap exists. Players do not automatically know extraction positions, the next room, enemies, traps, or other parties.

Torches illuminate nearby geometry and create risk by revealing the party. A carried torch occupies a hand unless attached equipment permits otherwise. Torches can be placed, extinguished, thrown, or destroyed. Closed doors block light and vision. Corners and walls block line of sight. Ambient dungeon art may show only a faint boundary immediately around the player, never readable enemies or loot in unlit space.

Special abilities can bend the rule with tradeoffs. The Eye of Cthulhu provides complete darkness vision but creates severe sensitivity to bright light. A Void Lantern produces darkness rather than light. Ranger equipment improves distant clarity inside valid visible space.

Eyes adjust to the dark. A player standing still in complete darkness, lit by nothing but their own faint glow, slowly comes to see 1.3 times as far around themselves; moving or stepping into light resets it. The price is stillness, and carrying no light. Two set bonuses deepen this, each at four pieces. The Archer set's Keen Sense sees 2.5 times as far once still and 1.8 times while moving, so the ranger's gift keeps rewarding observation. The Assassin set sees 3 times as far once still. Only the strongest applicable bonus counts; they do not multiply. Whatever this reveals is sight, not light: it never lights the player up for anything else.

## Combat

Combat is real time, deliberate, and skill based. Characters aim attacks, block, parry, dodge, manage stamina, control distance, and use doorways, bridges, furniture, traps, and elevation.

Running, heavy attacks, blocking, dodging, climbing, and jumping use stamina. Heavy armor protects well but is loud and expensive to move in. Light armor improves mobility and stealth but provides little forgiveness.

Weapon families have physical identities:

1. Swords are flexible and defensive.
2. Daggers are fast, quiet, and lethal from advantage.
3. Axes break armor, shields, doors, and objects.
4. Hammers punish plate and skeletons with stagger.
5. Spears and polearms control corridors but collide with cramped walls.
6. Bows reward vision and preparation.
7. Crossbows provide high ambush burst with long reloads.
8. Shields create cover, block sightlines, and protect teams.
9. Fist weapons enable mobility and environmental manipulation.
10. Magic focuses on utility, control, support, perception, and terrain.

## Archetypes

Knight: blocks passages, moves heavy objects, breaks reinforced doors, and protects allies.

Assassin: scouts silently, uses darkness, flanks, and punishes distracted targets.

Ranger: detects distant threats, identifies weak points, and controls long sightlines.

Thief: finds traps, opens locks, detects secrets, and improves loot movement.

Berserker: creates pressure through stagger, low health play, and aggressive recovery.

Cleric: identifies curses and undead, produces light, supports revives, and resists corruption.

Mystic: interacts with magical structures, controls space, and manipulates information.

## Items and rarity

Each item combines a base item, equipment tier, rarity, stat rolls, affixes, condition, and possibly a special trait. Tier represents material and dungeon depth. Rarity represents unusual rolls and mechanics. A high roll Rare can outperform a poor Legendary in raw use.

Rarities are Worn, Common, Uncommon, Rare, Epic, Legendary, Mythic, Relic, Artifact, and Named Unique. Legendary items guarantee an identity defining trait. Mythic and higher items should introduce unusual tactics. The rarest items must not simply multiply damage.

Example relics include Gatekeeper, a plantable tower shield; Horizon, a bow that reveals distant targets while holding aim; Bellringer, a hammer whose shockwaves attract distant enemies; Nothing, a dagger that produces no sound; and Hands of Atlas, which changes object and weapon handling.

## Armor sets

Set bonuses encourage behavior. Knight sets reward blocking doorways and protecting allies. Assassin sets reward concealment and broken line of sight. Archer sets, the ranger's armour, reward stationary observation and distance. Thief sets reward interaction, secrets, inventory management, and escape.

Mixed sets must remain competitive. A hybrid using two Knight, two Assassin, and two Archer pieces should have a legitimate purpose.

## Organs

Rare monster organs can be surgically installed. Surgery is expensive and risky. Organs create powerful tradeoffs and are major economic sinks.

Eyes modify vision. Hearts modify survival and recovery. Brains modify information and fear. Lungs modify stamina, gases, water, or breath abilities. Spines modify carrying, climbing, falling, and weapon handling.

Examples include Eye of Cthulhu, Golden Heart, Vampire Heart, Leviathan Lung, Spider Spine, Titan Spine, Oracle Brain, and Dragon Eye.

## Inventory, weight, and extraction

Inventory uses a limited grid. Large objects occupy multiple cells. Weight affects movement and stamina. Valuable heavy objects create escort decisions.

Extraction points vary. Some open periodically, need keys, require an item, follow a boss, or allow only one player. A player who dies loses carried loot unless a specific protection, binding, or insurance rule applies.

## Dungeon progression

Floors 1 to 3: Forgotten Catacombs. Iron, leather, bones, undead, basic secrets.

Floors 4 to 6: Plague Warrens. Poison, disease, rats, thieves, and contaminated loot.

Floors 7 to 9: Black Fortress. Blacksteel, royal soldiers, heavy weapons, and siege spaces.

Floors 10 to 12: Spider Abyss. Webs, vertical paths, poison, climbing, and strange organs.

Floors 13 to 15: Dragon Crypt. Fire, dragon equipment, elite armor, and large monsters.

Floors 16 to 18: The Void. Reality bending rooms, curses, assassins, and ancient organs.

Floor 19 and beyond: The Ancient City. Artifacts, uniques, hidden history, and world changing discoveries.

Hidden biomes include the Drowned Temple, Crystal Cavern, Blood Cathedral, Titan Graveyard, Moon Temple, Upside Down Library, Dragon Nursery, Merchant Vault, Forgotten Prison, and Celestial Observatory.

## PvPvE

The target is **six parties of three, eighteen players, in one instance**. Teams might never meet, but sound, opened doors, extinguished torches, corpses, and missing loot reveal activity. Proximity voice can create negotiation, deception, cooperation, and betrayal.

Build and balance the PvE vertical slice before multiplayer.

### Floor size is set by the party count

Eighteen players in one instance is a design constraint on the generator, not only a server number. **Meeting another party must read as an event rather than as the default.** A floor small enough that six parties are on top of each other from the first minute turns every descent into a deathmatch, which is not the game: the tension is supposed to come from not knowing whether anyone else is down there.

That is what sets floor size, and it is why floor size cannot wait for multiplayer. Every room template and every generator rule authored against a twelve room floor would have to be redone once the floor grew, so **the floors grow first and the multiplayer that needs them stays Phase 11**.

### Six parties need six ways in

A second consequence, recorded now so the generator is not built twice against a single entrance assumption: the floor currently has exactly one entrance, hardcoded to the first room grown. Six parties arriving through one door arrive on top of each other however large the floor is, so the generator eventually needs **several entry points, chosen far apart on the room graph**. The implementation is Phase 11; the assumption it invalidates is in the generator today.

## Economy

The economy includes equipment trading, crafting, repair, upgrading, rerolling, enchantment, binding, insurance, organ surgery, dungeon keys, cosmetics, and marketplace fees.

The external project memecoin is the blockchain based game currency. Currency design must not make the game pay to win. Powerful gear should create options and specialization, while player skill remains decisive.

### Entry, earning, and the limit on re-rolls

Players log in by connecting a wallet and must **hold at least 5,000 tokens** in it to play. The holding is a condition, never a payment: it stays in the player's wallet and is never taken. What a player spends in game comes from a separate deposit, so ordinary play never asks for a wallet signature.

**Players earn no currency from playing.** A run pays out in loot. The only currency earned from play comes from completing a contract or bounty. Everything else a player holds was bought, or earned by selling an item to another player.

**A single item may be re-rolled twice, at most.** This is the rule that keeps the game from being pay to win. With a currency that is bought rather than earned, an uncapped re-roll is the short path from spending money to owning the best item in the game; a cap turns currency into a bounded number of attempts on gear that still has to be found. A third re-roll is not for sale at any price.

See [decision 0013](decisions/0013-one-hard-capped-currency-and-a-closed-loop.md) for the supply model and [decision 0014](decisions/0014-a-wallet-holding-buys-entry-and-two-re-rolls-an-item.md) for entry and re-rolls.

Major items retain provenance such as finder, dungeon depth, prior owners, player kills, and boss kills. Famous weapons can earn permanent names through play.

## Seasons

Do not wipe valuable player items each season. Seasons introduce wings, monsters, bosses, organs, item families, environmental rules, and events. Examples include Blood Moon, Golden Depth, Dragon Hunt, Plague, Eclipse, and Goblin Market.


---

## Build status — 20 September 2026

What actually exists, as distinct from what is designed above. Everything in the
rest of this document that is not listed here is still a plan.

### Playable now, offline

A run: descend into a generated floor, move, sprint, dodge, use stamina, carry a
torch, open and close doors, fight three skeleton variants, loot urns and
corpses, manage a grid inventory, take the stairs down or extract, and come home
to a stash that survives a restart. One locked door per four, with a key. Traps.
An organ that changes how you see, installed at a cost and removable.

**Floors are 48 rooms** with corridors between the chambers, sized for the
PvPvE target above rather than for one player. **Darkness is the real system**:
a visibility polygon with line of sight, light radius, door state and explored
memory, and unlit rooms stay black however close you stand.

Everything is drawn by code at 960x540 with 32 pixel tiles and 64 pixel
characters — tiles, props, fixtures, item icons, the interface font, and the
character sheets. There is no hand-drawn asset anywhere in the game.

### Built and not yet connected to the game

**The authoritative server** (`services/game-api/`). It owns identity, the
balance, the ledger, and — as of this week — item rows, runs and loot claims.
It mints loot from the game's own content, exported to `shared/schemas/`. The
game does not talk to it yet: the client still runs on its local save, which is
now explicitly a development mode rather than how the game works.

**The currency ledger**: one hard-capped token, double entry, append-only at the
database privilege level, with the treasury allocation minted and the rest
deliberately not.

**The entry requirement**: connect a wallet, hold 5,000. Tested against a
holdings table that Phase 10's indexer will fill from the chain.

### Known gaps, and they are the interesting ones

**There is no way to earn currency.** The extraction reward was removed because
a hard-capped supply cannot fund a faucet, and the things meant to replace it —
contracts, bounties and the marketplace — do not exist. A new player today has
loot and no coin, which means repair, insurance, torch upgrades and surgery are
all unreachable. **This is the single biggest gap between the current build and
a playable economy.**

**Re-rolling is not implemented.** The rule is decided and the cap is enforced
in two places; the act of re-rolling is not written, because it changes what an
item is and that belongs to the server.

**The client still simulates its own run.** Movement, combat and death are
decided on the player's machine. The server owning outcomes means a modified
client cannot create an item or alter a balance, but it can still lie about its
own run. Closing that is Phase 11.

**No wallet login yet.** Phase 10. Accounts are device-based for development.

### Phase position

Phases 0 to 8 are complete. Phase 9 is most of the way through: the service,
identity, the ledger, minting, and the run and item tables are done; the run
lifecycle endpoints, settlement, the sinks and the client's half remain. Phases
10 to 13 — chain, multiplayer, content, production review — have not started.

No mainnet deployment, token sale, liquidity launch or real money transaction
has been made or is authorised.
